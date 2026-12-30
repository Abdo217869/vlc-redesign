from __future__ import annotations

import ctypes
import math
import os
import random
import threading
import time
from datetime import datetime
from pathlib import Path
from typing import Any, Optional

from PySide6.QtCore import QObject, Property, QTimer, Signal, Slot

from core.audio_output import CHANNELS, FRAME_BYTES, SAMPLE_RATE, QtAudioBridge
from core.library_manager import AUDIO_EXTS, LibraryManager, format_hms_ms
from core.settings_manager import SettingsManager
from core.thumbnail_provider import FramePreviewExtractor
from core.video_renderer import VideoFrameBuffer


def _bootstrap_vlc_dll() -> Optional[str]:
    candidates = [
        os.environ.get("VLC_DIR", ""),
        str(Path(__file__).resolve().parent.parent / "vlc"),
        r"C:\Program Files\VideoLAN\VLC",
        r"C:\Program Files (x86)\VideoLAN\VLC",
    ]
    for folder in candidates:
        if folder and os.path.isfile(os.path.join(folder, "libvlc.dll")):
            try:
                os.add_dll_directory(folder)
            except Exception:
                pass
            os.environ["PATH"] = folder + os.pathsep + os.environ.get("PATH", "")
            plugins = os.path.join(folder, "plugins")
            if os.path.isdir(plugins):
                os.environ["VLC_PLUGIN_PATH"] = plugins
            return folder
    return None


VLC_DLL_DIR = _bootstrap_vlc_dll()
try:
    import vlc  # type: ignore
except Exception:
    vlc = None


EQ_BAND_FREQS = ["60Hz", "170Hz", "310Hz", "600Hz", "1kHz", "3kHz", "6kHz", "12kHz", "14kHz", "16kHz"]


class VlcEngine(QObject):
    """Real libVLC playback engine exposing full media controls, tracks, EQ, chapters, A-B loop,
    sleep timer, snapshots, clip recording, queue management, and live audio meter to QML."""

    stateChanged = Signal()
    mediaChanged = Signal()
    timeChanged = Signal()
    volumeChanged = Signal()
    tracksChanged = Signal()
    chaptersChanged = Signal()
    queueChanged = Signal()
    rateChanged = Signal()
    abLoopChanged = Signal()
    sleepTimerChanged = Signal()
    equalizerChanged = Signal()
    recordingChanged = Signal()
    audioLevelChanged = Signal()
    osdMessage = Signal(str)

    def __init__(
        self,
        settings: SettingsManager,
        library: LibraryManager,
        frame_buffer: VideoFrameBuffer,
        preview_extractor: FramePreviewExtractor,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._settings = settings
        self._library = library
        self._frame_buffer = frame_buffer
        self._preview = preview_extractor

        self._inst = None
        self._mp = None
        self._rec_mp = None
        self._eq = None
        self._cb_refs: list[Any] = []

        self._current_path = ""
        self._current_title = ""
        self._current_artist = ""
        self._current_album = ""
        self._current_cover_url = ""
        self._is_audio_only = False
        self._is_playing = False
        self._has_media = False
        self._duration_ms = 0
        self._position_ms = 0
        self._volume = int(self._settings.get("volume") or 85)
        self._muted = False
        self._rate = float(self._settings.get("default_speed") or 1.0)
        self._aspect_ratio = str(self._settings.get("default_aspect_ratio") or "Default")

        # Tracks, Chapters & Titles
        self._audio_tracks: list[dict[str, Any]] = []
        self._sub_tracks: list[dict[str, Any]] = []
        self._video_tracks: list[dict[str, Any]] = []
        self._chapters: list[dict[str, Any]] = []
        self._titles: list[dict[str, Any]] = []
        self._audio_delay_ms = 0
        self._sub_delay_ms = 0

        # Queue
        self._queue: list[dict[str, Any]] = []
        self._queue_index = -1
        self._shuffle = False
        self._repeat_mode = 0  # 0=off, 1=all, 2=one

        # A-B loop
        self._ab_a = -1
        self._ab_b = -1

        # Sleep timer
        self._sleep_mode = "off"  # off | minutes | end_track
        self._sleep_remaining_sec = 0

        # Recording
        self._is_recording = False
        self._record_output_path = ""
        self._thumb_captured_for = ""

        # Equalizer
        self._eq_enabled = bool(self._settings.get("eq_enabled"))
        self._eq_preamp = float(self._settings.get("eq_preamp") or 0.0)
        self._eq_bands = list(self._settings.get("eq_bands") or [0.0] * 10)
        self._eq_presets: list[str] = []

        # Live real audio VU meter (fed from libVLC S16N PCM via QtAudioBridge)
        self._audio_level_l = 0.0
        self._audio_level_r = 0.0
        self._audio_bridge: Optional[QtAudioBridge] = None
        self._use_audio_callbacks = False
        try:
            self._audio_bridge = QtAudioBridge(self)
            self._audio_bridge.set_volume(self._volume)
            self._audio_bridge.set_muted(self._muted)
            self._audio_bridge.levelsUpdated.connect(self._on_real_audio_levels)
        except Exception:
            self._audio_bridge = None

        self._init_vlc()

        # Playback poll timer (200ms)
        self._poll_timer = QTimer(self)
        self._poll_timer.setInterval(200)
        self._poll_timer.timeout.connect(self._poll_state)
        self._poll_timer.start()

        # Sleep timer 1-second tick
        self._sleep_timer = QTimer(self)
        self._sleep_timer.setInterval(1000)
        self._sleep_timer.timeout.connect(self._tick_sleep_timer)
        self._sleep_timer.start()

        # Periodic resume save timer (every 5s)
        self._resume_timer = QTimer(self)
        self._resume_timer.setInterval(5000)
        self._resume_timer.timeout.connect(self._persist_resume_position)
        self._resume_timer.start()

    def _init_vlc(self) -> None:
        if vlc is None:
            return
        args = [
            "--no-video-title-show",
            "--no-osd",
            "--sub-autodetect-file",
            f"--file-caching={int(self._settings.get('file_caching_ms') or 300)}",
            f"--network-caching={int(self._settings.get('network_caching_ms') or 1000)}",
        ]
        if self._settings.get("hw_decode"):
            args.append("--avcodec-hw=any")
        else:
            args.append("--avcodec-hw=none")
        threads = int(self._settings.get("decode_threads") or 0)
        if threads > 0:
            args.append(f"--avcodec-threads={threads}")

        self._inst = vlc.Instance(*args)
        self._mp = self._inst.media_player_new()
        self._mp.audio_set_volume(self._volume)

        # Register RV32 video callbacks into VideoFrameBuffer
        # Note: python-vlc's built-in VideoFormatCb uses c_char_p (immutable bytes in Python),
        # so we define a raw CFUNCTYPE with c_void_p for chroma and write "RV32" via memmove.
        fb = self._frame_buffer

        raw_format_cb_type = ctypes.CFUNCTYPE(
            ctypes.c_uint,
            ctypes.POINTER(ctypes.c_void_p),
            ctypes.c_void_p,
            ctypes.POINTER(ctypes.c_uint),
            ctypes.POINTER(ctypes.c_uint),
            ctypes.POINTER(ctypes.c_uint),
            ctypes.POINTER(ctypes.c_uint),
        )

        @raw_format_cb_type
        def _format_cb(opaque, chroma_ptr, width, height, pitches, lines):
            ctypes.memmove(chroma_ptr, b"RV32", 4)
            w = max(2, int(width[0]))
            h = max(2, int(height[0]))
            fb.configure(w, h)
            pitches[0] = w * 4
            lines[0] = h
            return 1

        cast_format_cb = ctypes.cast(_format_cb, vlc.CallbackDecorators.VideoFormatCb)

        @vlc.CallbackDecorators.VideoCleanupCb
        def _cleanup_cb(opaque):
            return None

        @vlc.CallbackDecorators.VideoLockCb
        def _lock_cb(opaque, planes):
            ptr = fb.back_buffer_ptr()
            planes[0] = ptr
            return None

        @vlc.CallbackDecorators.VideoUnlockCb
        def _unlock_cb(opaque, picture, planes):
            return None

        @vlc.CallbackDecorators.VideoDisplayCb
        def _display_cb(opaque, picture):
            fb.swap_and_notify()

        self._cb_refs = [_format_cb, cast_format_cb, _cleanup_cb, _lock_cb, _unlock_cb, _display_cb]
        self._mp.video_set_format_callbacks(cast_format_cb, _cleanup_cb)
        self._mp.video_set_callbacks(_lock_cb, _unlock_cb, _display_cb, None)

        # Register real PCM audio callbacks when using auto output and QtAudioBridge is ready
        aout_setting = str(self._settings.get("audio_output") or "auto").lower()
        self._use_audio_callbacks = bool(
            aout_setting == "auto" and self._audio_bridge is not None and self._audio_bridge.is_ready
        )
        if self._use_audio_callbacks and self._audio_bridge is not None:
            ab = self._audio_bridge

            @vlc.CallbackDecorators.AudioPlayCb
            def _a_play(opaque, samples, count, pts):
                if samples and count > 0:
                    raw = ctypes.string_at(samples, int(count) * FRAME_BYTES)
                    ab.push_pcm(raw)

            @vlc.CallbackDecorators.AudioPauseCb
            def _a_pause(opaque, pts):
                ab.on_pause()

            @vlc.CallbackDecorators.AudioResumeCb
            def _a_resume(opaque, pts):
                ab.on_resume()

            @vlc.CallbackDecorators.AudioFlushCb
            def _a_flush(opaque, pts):
                ab.on_flush()

            @vlc.CallbackDecorators.AudioDrainCb
            def _a_drain(opaque):
                return None

            self._cb_refs.extend([_a_play, _a_pause, _a_resume, _a_flush, _a_drain])
            self._mp.audio_set_format("S16N", SAMPLE_RATE, CHANNELS)
            self._mp.audio_set_callbacks(_a_play, _a_pause, _a_resume, _a_flush, _a_drain, None)

        # Load libVLC built-in equalizer presets
        try:
            cnt = vlc.libvlc_audio_equalizer_get_preset_count()
            self._eq_presets = [
                vlc.libvlc_audio_equalizer_get_preset_name(i).decode("utf-8", errors="ignore")
                for i in range(cnt)
            ]
        except Exception:
            self._eq_presets = ["Flat", "Classical", "Club", "Dance", "Full bass", "Pop", "Rock", "Soft"]

        if self._eq_enabled:
            self._apply_equalizer()

    # --- Properties ---
    @Property(str, constant=True)
    def vlcVersion(self) -> str:
        if vlc is None:
            return "libVLC unavailable"
        try:
            return vlc.libvlc_get_version().decode("utf-8", errors="ignore")
        except Exception:
            return "libVLC 3.x"

    @Property(bool, notify=stateChanged)
    def isPlaying(self) -> bool:
        return self._is_playing

    @Property(bool, notify=mediaChanged)
    def hasMedia(self) -> bool:
        return self._has_media

    @Property(bool, notify=mediaChanged)
    def isAudioOnly(self) -> bool:
        return self._is_audio_only

    @Property(str, notify=mediaChanged)
    def currentPath(self) -> str:
        return self._current_path

    @Property(str, notify=mediaChanged)
    def currentTitle(self) -> str:
        return self._current_title

    @Property(str, notify=mediaChanged)
    def currentArtist(self) -> str:
        return self._current_artist

    @Property(str, notify=mediaChanged)
    def currentAlbum(self) -> str:
        return self._current_album

    @Property(str, notify=mediaChanged)
    def currentCoverUrl(self) -> str:
        return self._current_cover_url

    @Property(int, notify=timeChanged)
    def positionMs(self) -> int:
        return self._position_ms

    @Property(int, notify=timeChanged)
    def durationMs(self) -> int:
        return self._duration_ms

    @Property(str, notify=timeChanged)
    def positionText(self) -> str:
        return format_hms_ms(self._position_ms)

    @Property(str, notify=timeChanged)
    def durationText(self) -> str:
        return format_hms_ms(self._duration_ms)

    @Property(float, notify=timeChanged)
    def progress(self) -> float:
        return (self._position_ms / self._duration_ms) if self._duration_ms > 0 else 0.0

    @Property(int, notify=volumeChanged)
    def volume(self) -> int:
        return self._volume

    @Property(bool, notify=volumeChanged)
    def muted(self) -> bool:
        return self._muted

    @Property(float, notify=rateChanged)
    def playbackRate(self) -> float:
        return self._rate

    @Property(str, notify=stateChanged)
    def aspectRatio(self) -> str:
        return self._aspect_ratio

    @Property("QVariantList", notify=tracksChanged)
    def audioTracks(self) -> list[dict[str, Any]]:
        return self._audio_tracks

    @Property("QVariantList", notify=tracksChanged)
    def subtitleTracks(self) -> list[dict[str, Any]]:
        return self._sub_tracks

    @Property(int, notify=tracksChanged)
    def audioDelayMs(self) -> int:
        return self._audio_delay_ms

    @Property(int, notify=tracksChanged)
    def subtitleDelayMs(self) -> int:
        return self._sub_delay_ms

    @Property("QVariantList", notify=chaptersChanged)
    def chapters(self) -> list[dict[str, Any]]:
        return self._chapters

    @Property("QVariantList", notify=chaptersChanged)
    def titles(self) -> list[dict[str, Any]]:
        return self._titles

    @Property("QVariantList", notify=tracksChanged)
    def videoTracks(self) -> list[dict[str, Any]]:
        return self._video_tracks

    @Property(bool, notify=stateChanged)
    def hasRealAudioMeter(self) -> bool:
        return self._use_audio_callbacks

    @Property("QVariantList", notify=queueChanged)
    def queue(self) -> list[dict[str, Any]]:
        return self._queue

    @Property(int, notify=queueChanged)
    def queueIndex(self) -> int:
        return self._queue_index

    @Property(bool, notify=queueChanged)
    def shuffle(self) -> bool:
        return self._shuffle

    @Property(int, notify=queueChanged)
    def repeatMode(self) -> int:
        return self._repeat_mode

    @Property(int, notify=abLoopChanged)
    def abLoopA(self) -> int:
        return self._ab_a

    @Property(int, notify=abLoopChanged)
    def abLoopB(self) -> int:
        return self._ab_b

    @Property(bool, notify=abLoopChanged)
    def abLoopActive(self) -> bool:
        return self._ab_a >= 0 and self._ab_b > self._ab_a

    @Property(str, notify=sleepTimerChanged)
    def sleepTimerMode(self) -> str:
        return self._sleep_mode

    @Property(int, notify=sleepTimerChanged)
    def sleepRemainingSeconds(self) -> int:
        return self._sleep_remaining_sec

    @Property(bool, notify=recordingChanged)
    def isRecording(self) -> bool:
        return self._is_recording

    @Property(bool, notify=equalizerChanged)
    def eqEnabled(self) -> bool:
        return self._eq_enabled

    @Property(float, notify=equalizerChanged)
    def eqPreamp(self) -> float:
        return self._eq_preamp

    @Property("QVariantList", notify=equalizerChanged)
    def eqBands(self) -> list[float]:
        return self._eq_bands

    @Property("QVariantList", constant=True)
    def eqPresets(self) -> list[str]:
        return self._eq_presets

    @Property("QVariantList", constant=True)
    def eqBandLabels(self) -> list[str]:
        return EQ_BAND_FREQS

    @Property(float, notify=audioLevelChanged)
    def audioLevelLeft(self) -> float:
        return self._audio_level_l

    @Property(float, notify=audioLevelChanged)
    def audioLevelRight(self) -> float:
        return self._audio_level_r

    # --- Core Playback Slots ---
    @Slot(str)
    def openMedia(self, path_or_url: str) -> None:
        self._load_media(path_or_url, add_to_queue=True)

    @Slot("QVariantList", int)
    def playList(self, paths: list[str], start_index: int = 0) -> None:
        if hasattr(paths, "toVariant"):
            paths = paths.toVariant()
        cleaned = [str(p) for p in (paths or []) if p]
        if not cleaned:
            return
        self._queue = [self._make_queue_entry(p) for p in cleaned]
        idx = max(0, min(start_index, len(self._queue) - 1))
        self._queue_index = idx
        self.queueChanged.emit()
        self._load_media(self._queue[idx]["path"], add_to_queue=False)

    def _make_queue_entry(self, path_or_url: str) -> dict[str, Any]:
        is_net = path_or_url.startswith(("http://", "https://", "rtsp://", "smb://"))
        title = path_or_url.split("/")[-1] if is_net else Path(path_or_url).stem
        ext = Path(path_or_url).suffix.lower() if not is_net else ""
        return {
            "path": path_or_url,
            "title": title or path_or_url,
            "media_type": "audio" if ext in AUDIO_EXTS else "video",
        }

    def _load_media(self, path_or_url: str, add_to_queue: bool = True) -> None:
        if not path_or_url or self._mp is None or self._inst is None:
            return
        self._persist_resume_position()
        if self._is_recording:
            self.stopRecording()

        # Normalize local file URL if dropped from QML
        if path_or_url.startswith("file:///"):
            from urllib.parse import unquote, urlparse
            path_or_url = unquote(urlparse(path_or_url).path)
            if os.name == "nt" and len(path_or_url) > 2 and path_or_url[2] == ":":
                path_or_url = path_or_url[1:]
        is_net = path_or_url.startswith(("http://", "https://", "rtsp://", "mms://", "udp://", "rtp://", "smb://", "ftp://"))
        if not is_net:
            path_or_url = os.path.normpath(path_or_url)

        if add_to_queue:
            existing_idx = next((i for i, q in enumerate(self._queue) if q["path"] == path_or_url), -1)
            if existing_idx >= 0:
                self._queue_index = existing_idx
            else:
                self._queue.append(self._make_queue_entry(path_or_url))
                self._queue_index = len(self._queue) - 1
            self.queueChanged.emit()

        self._frame_buffer.clear()
        self._ab_a = -1
        self._ab_b = -1
        self.abLoopChanged.emit()
        self._thumb_captured_for = ""

        media = self._inst.media_new(path_or_url)
        if is_net:
            caching = int(self._settings.get("network_caching_ms") or 1000)
            media.add_option(f":network-caching={caching}")
        self._mp.set_media(media)
        self._mp.play()
        self._mp.set_rate(self._rate)
        self._mp.audio_set_volume(0 if self._muted else self._volume)

        self._current_path = path_or_url
        self._has_media = True
        self._is_playing = True
        ext = Path(path_or_url).suffix.lower() if not is_net else ""
        self._is_audio_only = ext in AUDIO_EXTS

        # Pull rich metadata if indexed
        self._current_title = path_or_url.split("/")[-1] if is_net else Path(path_or_url).stem
        self._current_artist = ""
        self._current_album = ""
        self._current_cover_url = ""
        if not is_net:
            self._library.upsertMediaFile(path_or_url)
            for item in (self._library.songs if self._is_audio_only else self._library.videos):
                if os.path.normpath(item["path"]) == path_or_url:
                    self._current_title = item.get("title") or self._current_title
                    self._current_artist = item.get("artist") or ""
                    self._current_album = item.get("album") or ""
                    self._current_cover_url = item.get("thumb_url") or ""
                    break

        self._preview.set_media(path_or_url)
        self.mediaChanged.emit()
        self.stateChanged.emit()

        # Check resume position
        resume_mode = str(self._settings.get("resume_behavior") or "always")
        if not is_net and self._settings.get("remember_position") and resume_mode != "never":
            saved_pos = self._library.getResumePosition(path_or_url)
            if saved_pos > 4000:
                QTimer.singleShot(650, lambda p=saved_pos: self._apply_resume(p))

        # Apply video adjustments after media initializes
        QTimer.singleShot(700, self._refresh_tracks_and_chapters)
        QTimer.singleShot(900, self._apply_video_adjustments)
        if self._eq_enabled:
            QTimer.singleShot(500, self._apply_equalizer)

        # Record in history
        self._library.recordPlaybackState(
            path_or_url,
            self._library.getResumePosition(path_or_url) if not is_net else 0,
            0,
            save_history=bool(self._settings.get("save_history")),
            remember_position=bool(self._settings.get("remember_position")),
        )

    def _apply_resume(self, pos_ms: int) -> None:
        if self._mp is not None and self._has_media:
            self._mp.set_time(int(pos_ms))
            self.osdMessage.emit(f"Resumed from {format_hms_ms(pos_ms)}")

    @Slot()
    def togglePlayPause(self) -> None:
        if self._mp is None:
            return
        if not self._has_media:
            if self._queue:
                self._load_media(self._queue[max(0, self._queue_index)]["path"], add_to_queue=False)
            return
        state = self._mp.get_state()
        if state == vlc.State.Ended:
            self._mp.stop()
            self._mp.play()
            self._is_playing = True
        else:
            self._mp.pause()
            self._is_playing = not self._is_playing
        self.stateChanged.emit()

    @Slot()
    def pause(self) -> None:
        if self._mp is not None and self._is_playing:
            self._mp.set_pause(1)
            self._is_playing = False
            self.stateChanged.emit()

    @Slot()
    def stop(self) -> None:
        self._persist_resume_position()
        if self._is_recording:
            self.stopRecording()
        if self._audio_bridge is not None:
            self._audio_bridge.on_flush()
        if self._mp is not None:
            self._mp.stop()
        self._frame_buffer.clear()
        self._is_playing = False
        self._position_ms = 0
        self.stateChanged.emit()
        self.timeChanged.emit()

    @Slot(float)
    def seekRatio(self, ratio: float) -> None:
        if self._mp is None or self._duration_ms <= 0:
            return
        ratio = max(0.0, min(1.0, float(ratio)))
        target = int(ratio * self._duration_ms)
        if self._audio_bridge is not None:
            self._audio_bridge.on_flush()
        self._mp.set_time(target)
        self._position_ms = target
        self.timeChanged.emit()

    @Slot(int)
    def seekMs(self, target_ms: int) -> None:
        if self._mp is None:
            return
        target = max(0, int(target_ms))
        if self._duration_ms > 0:
            target = min(target, self._duration_ms)
        if self._audio_bridge is not None:
            self._audio_bridge.on_flush()
        self._mp.set_time(target)
        self._position_ms = target
        self.timeChanged.emit()

    @Slot(int)
    def skipSeconds(self, delta_sec: int) -> None:
        if not self._has_media:
            return
        self.seekMs(self._position_ms + int(delta_sec) * 1000)
        sign = "+" if delta_sec > 0 else ""
        self.osdMessage.emit(f"{sign}{delta_sec}s")

    @Slot(int)
    def setVolume(self, vol: int) -> None:
        max_v = 200 if self._settings.get("allow_volume_boost") else 100
        self._volume = max(0, min(max_v, int(vol)))
        if self._volume > 0 and self._muted:
            self._muted = False
        if self._audio_bridge is not None:
            self._audio_bridge.set_volume(self._volume)
            self._audio_bridge.set_muted(self._muted)
        if self._mp is not None and not self._use_audio_callbacks:
            self._mp.audio_set_volume(0 if self._muted else self._volume)
        self._settings.set("volume", self._volume)
        self.volumeChanged.emit()

    @Slot()
    def toggleMute(self) -> None:
        self._muted = not self._muted
        if self._audio_bridge is not None:
            self._audio_bridge.set_muted(self._muted)
        if self._mp is not None and not self._use_audio_callbacks:
            self._mp.audio_set_volume(0 if self._muted else self._volume)
        self.volumeChanged.emit()
        self.osdMessage.emit("Muted" if self._muted else f"Volume {self._volume}%")

    @Slot(int)
    def setTitle(self, index: int) -> None:
        if self._mp is not None:
            self._mp.set_title(int(index))
            self._refresh_tracks_and_chapters()

    @Slot(int)
    def setVideoTrack(self, track_id: int) -> None:
        if self._mp is not None:
            self._mp.video_set_track(int(track_id))
            self._refresh_tracks_and_chapters()

    @Slot(float)
    def setPlaybackRate(self, rate: float) -> None:
        self._rate = round(max(0.25, min(3.0, float(rate))), 2)
        if self._mp is not None:
            self._mp.set_rate(self._rate)
        self.rateChanged.emit()
        self.osdMessage.emit(f"Speed {self._rate}x")

    @Slot(float)
    def adjustPlaybackRate(self, delta: float) -> None:
        self.setPlaybackRate(self._rate + delta)

    @Slot(str)
    def setAspectRatio(self, ratio: str) -> None:
        self._aspect_ratio = ratio
        self._settings.set("default_aspect_ratio", ratio)
        self.stateChanged.emit()
        self.osdMessage.emit(f"Aspect: {ratio}")

    # --- Audio & Subtitle Tracks ---
    @Slot()
    def refreshTracks(self) -> None:
        self._refresh_tracks_and_chapters()

    def _refresh_tracks_and_chapters(self) -> None:
        if self._mp is None or not self._has_media:
            return
        try:
            a_desc = self._mp.audio_get_track_description() or []
            curr_a = self._mp.audio_get_track()
            self._audio_tracks = [
                {
                    "id": int(tid),
                    "name": (name.decode("utf-8", errors="ignore") if isinstance(name, bytes) else str(name)),
                    "active": int(tid) == curr_a,
                }
                for tid, name in a_desc
            ]
        except Exception:
            self._audio_tracks = []

        try:
            s_desc = self._mp.video_get_spu_description() or []
            curr_s = self._mp.video_get_spu()
            self._sub_tracks = [
                {
                    "id": int(tid),
                    "name": (name.decode("utf-8", errors="ignore") if isinstance(name, bytes) else str(name)),
                    "active": int(tid) == curr_s,
                }
                for tid, name in s_desc
            ]
        except Exception:
            self._sub_tracks = []

        # Real Chapters via libvlc_media_player_get_full_chapter_descriptions
        try:
            curr_ch = self._mp.get_chapter()
            ch_list = []
            ch_pp = ctypes.POINTER(vlc.ChapterDescription)()
            n_ch = vlc.libvlc_media_player_get_full_chapter_descriptions(
                self._mp, -1, ctypes.byref(ch_pp)
            )
            if n_ch > 0 and ch_pp:
                arr = ctypes.cast(ch_pp, ctypes.POINTER(ctypes.POINTER(vlc.ChapterDescription) * n_ch)).contents
                for i in range(n_ch):
                    desc = arr[i].contents
                    raw_name = desc.name.decode("utf-8", errors="ignore").strip() if desc.name else ""
                    t_ms = max(0, int(desc.time_offset))
                    d_ms = max(0, int(desc.duration))
                    ch_list.append({
                        "index": i,
                        "name": raw_name or f"Chapter {i + 1}",
                        "time_ms": t_ms,
                        "duration_ms": d_ms,
                        "time_str": format_hms_ms(t_ms),
                        "active": i == curr_ch,
                    })
                vlc.libvlc_chapter_descriptions_release(ch_pp, n_ch)
            self._chapters = ch_list
        except Exception:
            self._chapters = []

        # Real Titles (DVD / Blu-ray / MKV editions)
        try:
            curr_t = self._mp.get_title()
            t_list = []
            t_pp = ctypes.POINTER(vlc.TitleDescription)()
            n_t = vlc.libvlc_media_player_get_full_title_descriptions(
                self._mp, ctypes.byref(t_pp)
            )
            if n_t > 0 and t_pp:
                arr = ctypes.cast(t_pp, ctypes.POINTER(ctypes.POINTER(vlc.TitleDescription) * n_t)).contents
                for i in range(n_t):
                    desc = arr[i].contents
                    raw_name = desc.name.decode("utf-8", errors="ignore").strip() if desc.name else ""
                    d_ms = max(0, int(desc.duration))
                    t_list.append({
                        "index": i,
                        "name": raw_name or f"Title {i + 1}",
                        "duration_ms": d_ms,
                        "duration_str": format_hms_ms(d_ms),
                        "active": i == curr_t,
                    })
                vlc.libvlc_title_descriptions_release(t_pp, n_t)
            self._titles = t_list
        except Exception:
            self._titles = []

        # Video Tracks
        try:
            v_desc = self._mp.video_get_track_description() or []
            curr_v = self._mp.video_get_track()
            self._video_tracks = [
                {
                    "id": int(tid),
                    "name": (name.decode("utf-8", errors="ignore") if isinstance(name, bytes) else str(name)),
                    "active": int(tid) == curr_v,
                }
                for tid, name in v_desc
            ]
        except Exception:
            self._video_tracks = []

        self.tracksChanged.emit()
        self.chaptersChanged.emit()

    @Slot(int)
    def setAudioTrack(self, track_id: int) -> None:
        if self._mp is not None:
            self._mp.audio_set_track(int(track_id))
            self._refresh_tracks_and_chapters()

    @Slot()
    def cycleAudioTrack(self) -> None:
        if not self._audio_tracks:
            return
        ids = [t["id"] for t in self._audio_tracks]
        curr = self._mp.audio_get_track() if self._mp else -1
        nxt = ids[(ids.index(curr) + 1) % len(ids)] if curr in ids else ids[0]
        self.setAudioTrack(nxt)
        name = next((t["name"] for t in self._audio_tracks if t["id"] == nxt), str(nxt))
        self.osdMessage.emit(f"Audio: {name}")

    @Slot(int)
    def setSubtitleTrack(self, track_id: int) -> None:
        if self._mp is not None:
            self._mp.video_set_spu(int(track_id))
            self._refresh_tracks_and_chapters()

    @Slot()
    def cycleSubtitleTrack(self) -> None:
        if not self._sub_tracks:
            return
        ids = [t["id"] for t in self._sub_tracks]
        curr = self._mp.video_get_spu() if self._mp else -1
        nxt = ids[(ids.index(curr) + 1) % len(ids)] if curr in ids else ids[0]
        self.setSubtitleTrack(nxt)
        name = next((t["name"] for t in self._sub_tracks if t["id"] == nxt), str(nxt))
        self.osdMessage.emit(f"Subtitles: {name}")

    @Slot(str)
    def addSubtitleFile(self, file_path: str) -> None:
        if not file_path or self._mp is None:
            return
        if file_path.startswith("file:///"):
            from urllib.parse import unquote, urlparse
            file_path = unquote(urlparse(file_path).path)
            if os.name == "nt" and len(file_path) > 2 and file_path[2] == ":":
                file_path = file_path[1:]
        if os.path.isfile(file_path):
            uri = Path(file_path).as_uri()
            try:
                self._mp.add_slave(vlc.MediaSlaveType.subtitle, uri, True)
            except Exception:
                self._mp.video_set_subtitle_file(file_path)
            QTimer.singleShot(300, self._refresh_tracks_and_chapters)
            self.osdMessage.emit(f"Subtitle loaded: {Path(file_path).name}")

    @Slot(int)
    def setAudioDelayMs(self, delay_ms: int) -> None:
        self._audio_delay_ms = int(delay_ms)
        if self._mp is not None:
            self._mp.audio_set_delay(self._audio_delay_ms * 1000)
        self.tracksChanged.emit()

    @Slot(int)
    def setSubtitleDelayMs(self, delay_ms: int) -> None:
        self._sub_delay_ms = int(delay_ms)
        if self._mp is not None:
            self._mp.video_set_spu_delay(self._sub_delay_ms * 1000)
        self.tracksChanged.emit()

    @Slot(int)
    def setChapter(self, index: int) -> None:
        if self._mp is not None:
            self._mp.set_chapter(int(index))
            self._refresh_tracks_and_chapters()

    # --- Queue Management ---
    @Slot(str)
    def addToQueue(self, path_or_url: str) -> None:
        if not path_or_url:
            return
        self._queue.append(self._make_queue_entry(path_or_url))
        self.queueChanged.emit()
        self.osdMessage.emit("Added to queue")

    @Slot(str)
    def playNextInQueue(self, path_or_url: str) -> None:
        if not path_or_url:
            return
        ins = max(0, self._queue_index + 1)
        self._queue.insert(ins, self._make_queue_entry(path_or_url))
        self.queueChanged.emit()
        self.osdMessage.emit("Queued to play next")

    @Slot(int)
    def playQueueIndex(self, index: int) -> None:
        if 0 <= index < len(self._queue):
            self._queue_index = index
            self.queueChanged.emit()
            self._load_media(self._queue[index]["path"], add_to_queue=False)

    @Slot(int)
    def removeQueueIndex(self, index: int) -> None:
        if 0 <= index < len(self._queue):
            self._queue.pop(index)
            if index < self._queue_index:
                self._queue_index -= 1
            elif index == self._queue_index:
                self._queue_index = min(self._queue_index, len(self._queue) - 1)
            self.queueChanged.emit()

    @Slot(int, int)
    def moveQueueItem(self, from_idx: int, to_idx: int) -> None:
        if 0 <= from_idx < len(self._queue) and 0 <= to_idx < len(self._queue):
            item = self._queue.pop(from_idx)
            self._queue.insert(to_idx, item)
            if self._queue_index == from_idx:
                self._queue_index = to_idx
            self.queueChanged.emit()

    @Slot()
    def clearQueue(self) -> None:
        self._queue = []
        self._queue_index = -1
        self.queueChanged.emit()

    @Slot()
    def nextTrack(self) -> None:
        if not self._queue:
            return
        if self._repeat_mode == 2:
            self.seekMs(0)
            if not self._is_playing:
                self.togglePlayPause()
            return
        if self._shuffle and len(self._queue) > 1:
            choices = [i for i in range(len(self._queue)) if i != self._queue_index]
            nxt = random.choice(choices)
        else:
            nxt = self._queue_index + 1
            if nxt >= len(self._queue):
                if self._repeat_mode == 1:
                    nxt = 0
                else:
                    return
        self.playQueueIndex(nxt)

    @Slot()
    def previousTrack(self) -> None:
        if self._position_ms > 4000:
            self.seekMs(0)
            return
        if not self._queue:
            return
        prev = self._queue_index - 1
        if prev < 0:
            prev = len(self._queue) - 1 if self._repeat_mode == 1 else 0
        self.playQueueIndex(prev)

    @Slot()
    def toggleShuffle(self) -> None:
        self._shuffle = not self._shuffle
        self.queueChanged.emit()

    @Slot()
    def cycleRepeatMode(self) -> None:
        self._repeat_mode = (self._repeat_mode + 1) % 3
        self.queueChanged.emit()

    # --- A-B Loop ---
    @Slot()
    def toggleAbLoopStep(self) -> None:
        if not self._has_media:
            return
        if self._ab_a < 0:
            self._ab_a = self._position_ms
            self._ab_b = -1
            self.osdMessage.emit(f"A-B Loop: Point A = {format_hms_ms(self._ab_a)}")
        elif self._ab_b < 0:
            if self._position_ms > self._ab_a + 300:
                self._ab_b = self._position_ms
                self.osdMessage.emit(f"A-B Loop Active ({format_hms_ms(self._ab_a)} - {format_hms_ms(self._ab_b)})")
            else:
                self._ab_a = self._position_ms
        else:
            self._ab_a = -1
            self._ab_b = -1
            self.osdMessage.emit("A-B Loop Cleared")
        self.abLoopChanged.emit()

    @Slot()
    def clearAbLoop(self) -> None:
        self._ab_a = -1
        self._ab_b = -1
        self.abLoopChanged.emit()

    # --- Sleep Timer ---
    @Slot(int)
    def setSleepTimerMinutes(self, minutes: int) -> None:
        if minutes <= 0:
            self._sleep_mode = "off"
            self._sleep_remaining_sec = 0
            self.osdMessage.emit("Sleep Timer Off")
        else:
            self._sleep_mode = "minutes"
            self._sleep_remaining_sec = int(minutes) * 60
            self.osdMessage.emit(f"Sleep Timer: {minutes} min")
        self.sleepTimerChanged.emit()

    @Slot()
    def setSleepEndOfTrack(self) -> None:
        self._sleep_mode = "end_track"
        self._sleep_remaining_sec = 0
        self.osdMessage.emit("Sleep Timer: End of current media")
        self.sleepTimerChanged.emit()

    # --- Equalizer (10-band real libVLC equalizer) ---
    @Slot(bool)
    def setEqEnabled(self, enabled: bool) -> None:
        self._eq_enabled = bool(enabled)
        self._settings.set("eq_enabled", self._eq_enabled)
        self._apply_equalizer()
        self.equalizerChanged.emit()

    @Slot(float)
    def setEqPreamp(self, preamp: float) -> None:
        self._eq_preamp = max(-20.0, min(20.0, float(preamp)))
        self._settings.set("eq_preamp", self._eq_preamp)
        self._apply_equalizer()
        self.equalizerChanged.emit()

    @Slot(int, float)
    def setEqBand(self, index: int, amp: float) -> None:
        if 0 <= index < 10:
            self._eq_bands[index] = max(-20.0, min(20.0, float(amp)))
            self._settings.set("eq_bands", list(self._eq_bands))
            self._apply_equalizer()
            self.equalizerChanged.emit()

    @Slot(int)
    def applyEqPresetIndex(self, preset_idx: int) -> None:
        if vlc is None:
            return
        try:
            eq = vlc.libvlc_audio_equalizer_new_from_preset(int(preset_idx))
            self._eq_preamp = float(vlc.libvlc_audio_equalizer_get_preamp(eq))
            self._eq_bands = [float(vlc.libvlc_audio_equalizer_get_amp_at_index(eq, i)) for i in range(10)]
            vlc.libvlc_audio_equalizer_release(eq)
            self._eq_enabled = True
            self._settings.set("eq_enabled", True)
            self._settings.set("eq_preamp", self._eq_preamp)
            self._settings.set("eq_bands", list(self._eq_bands))
            self._apply_equalizer()
            self.equalizerChanged.emit()
        except Exception:
            pass

    @Slot()
    def resetEqualizer(self) -> None:
        self._eq_preamp = 0.0
        self._eq_bands = [0.0] * 10
        self._settings.set("eq_preamp", 0.0)
        self._settings.set("eq_bands", list(self._eq_bands))
        self._apply_equalizer()
        self.equalizerChanged.emit()

    def _apply_equalizer(self) -> None:
        if vlc is None or self._mp is None:
            return
        try:
            if not self._eq_enabled:
                self._mp.set_equalizer(None)
                return
            eq = vlc.AudioEqualizer()
            eq.set_preamp(self._eq_preamp)
            for i, amp in enumerate(self._eq_bands[:10]):
                eq.set_amp_at_index(amp, i)
            self._eq = eq
            self._mp.set_equalizer(eq)
        except Exception:
            pass

    # --- Video Adjustments ---
    @Slot()
    def applyVideoAdjustments(self) -> None:
        self._apply_video_adjustments()

    def _apply_video_adjustments(self) -> None:
        if vlc is None or self._mp is None or not self._has_media:
            return
        try:
            b = float(self._settings.get("video_brightness") or 1.0)
            c = float(self._settings.get("video_contrast") or 1.0)
            s = float(self._settings.get("video_saturation") or 1.0)
            enable = (abs(b - 1.0) > 0.01) or (abs(c - 1.0) > 0.01) or (abs(s - 1.0) > 0.01)
            self._mp.video_set_adjust_int(vlc.VideoAdjustOption.Enable, 1 if enable else 0)
            if enable:
                self._mp.video_set_adjust_float(vlc.VideoAdjustOption.Brightness, b)
                self._mp.video_set_adjust_float(vlc.VideoAdjustOption.Contrast, c)
                self._mp.video_set_adjust_float(vlc.VideoAdjustOption.Saturation, s)
        except Exception:
            pass

    # --- Snapshot & Clip Recording ---
    @Slot(result=str)
    def takeSnapshot(self) -> str:
        if not self._has_media:
            return ""
        img = self._frame_buffer.grab_image()
        if img is None or img.isNull():
            self.osdMessage.emit("No video frame available for snapshot")
            return ""
        folder = Path(str(self._settings.get("snapshot_folder") or (Path.home() / "Pictures" / "VLC Snapshots")))
        folder.mkdir(parents=True, exist_ok=True)
        fmt = str(self._settings.get("snapshot_format") or "png").lower()
        ext = "jpg" if fmt in ("jpg", "jpeg") else "png"
        ts = datetime.now().strftime("%Y%m%d-%H%M%S")
        out = folder / f"vlc-snap-{ts}.{ext}"
        img.save(str(out), "JPEG" if ext == "jpg" else "PNG", 92)
        self.osdMessage.emit(f"Snapshot saved: {out.name}")
        return str(out)

    @Slot()
    def toggleRecording(self) -> None:
        if self._is_recording:
            self.stopRecording()
        else:
            self.startRecording()

    @Slot()
    def startRecording(self) -> None:
        if not self._has_media or self._inst is None or self._is_recording:
            return
        folder = Path(str(self._settings.get("record_folder") or (Path.home() / "Videos" / "VLC Recordings")))
        folder.mkdir(parents=True, exist_ok=True)
        fmt = str(self._settings.get("record_format") or "mp4").lower()
        mux = "ts" if fmt == "ts" else ("mkv" if fmt == "mkv" else "mp4")
        ts = datetime.now().strftime("%Y%m%d-%H%M%S")
        out = folder / f"vlc-rec-{ts}.{fmt}"
        self._record_output_path = str(out)

        try:
            rec_media = self._inst.media_new(self._current_path)
            start_sec = max(0, self._position_ms // 1000)
            if start_sec > 0 and not self._current_path.startswith(("http://", "https://", "rtsp://")):
                rec_media.add_option(f":start-time={start_sec}")
            safe_dst = str(out).replace("\\", "/")
            rec_media.add_option(f":sout=#std{{access=file,mux={mux},dst='{safe_dst}'}}")
            rec_media.add_option(":sout-keep")
            self._rec_mp = self._inst.media_player_new()
            self._rec_mp.set_media(rec_media)
            self._rec_mp.play()
            self._is_recording = True
            self.recordingChanged.emit()
            self.osdMessage.emit(f"Recording started -> {out.name}")
        except Exception as exc:
            self.osdMessage.emit(f"Recording error: {exc}")

    @Slot()
    def stopRecording(self) -> None:
        if not self._is_recording:
            return
        try:
            if self._rec_mp is not None:
                self._rec_mp.stop()
                self._rec_mp.release()
                self._rec_mp = None
        except Exception:
            pass
        self._is_recording = False
        self.recordingChanged.emit()
        self.osdMessage.emit(f"Recording saved: {Path(self._record_output_path).name}")

    # --- Internal Polling Timers ---
    def _poll_state(self) -> None:
        if self._mp is None or not self._has_media:
            return
        state = self._mp.get_state()
        playing_now = state in (vlc.State.Playing, vlc.State.Opening, vlc.State.Buffering)
        if playing_now != self._is_playing:
            self._is_playing = playing_now
            self.stateChanged.emit()

        dur = self._mp.get_length()
        pos = self._mp.get_time()
        changed = False
        if dur >= 0 and dur != self._duration_ms:
            self._duration_ms = dur
            changed = True
        if pos >= 0 and abs(pos - self._position_ms) >= 150:
            self._position_ms = pos
            changed = True
        if changed:
            self.timeChanged.emit()

        # Auto-capture library thumbnail once video has rendered a clean frame
        if (
            not self._is_audio_only
            and self._current_path
            and self._thumb_captured_for != self._current_path
            and pos > 1200
            and not self._current_path.startswith(("http://", "https://", "rtsp://"))
        ):
            img = self._frame_buffer.grab_image()
            if img is not None and not img.isNull():
                self._thumb_captured_for = self._current_path
                thumb_file = self._preview.capture_library_thumb(self._current_path, img)
                if thumb_file:
                    self._library.saveThumbForMedia(self._current_path, thumb_file)

        # A-B loop enforcement
        if self._ab_a >= 0 and self._ab_b > self._ab_a and pos >= self._ab_b:
            self._mp.set_time(self._ab_a)

        # End of track handling
        if state == vlc.State.Ended:
            if self._sleep_mode == "end_track":
                self._sleep_mode = "off"
                self.sleepTimerChanged.emit()
                self.stop()
                self.osdMessage.emit("Sleep Timer: Playback stopped")
                return
            if self._repeat_mode == 2:
                self._mp.stop()
                self._mp.play()
                return
            if self._settings.get("auto_play_next") and len(self._queue) > 1:
                self.nextTrack()

    @Slot(float, float)
    def _on_real_audio_levels(self, left: float, right: float) -> None:
        if abs(left - self._audio_level_l) > 0.004 or abs(right - self._audio_level_r) > 0.004:
            self._audio_level_l = left
            self._audio_level_r = right
            self.audioLevelChanged.emit()

    def _tick_sleep_timer(self) -> None:
        if self._sleep_mode != "minutes" or self._sleep_remaining_sec <= 0:
            return
        self._sleep_remaining_sec -= 1
        self.sleepTimerChanged.emit()
        if self._sleep_remaining_sec <= 0:
            self._sleep_mode = "off"
            self.sleepTimerChanged.emit()
            self.pause()
            self.osdMessage.emit("Sleep Timer expired — Playback paused")

    def _persist_resume_position(self) -> None:
        if self._has_media and self._current_path and self._settings.get("remember_position") and self._position_ms > 2000:
            self._library.updateResumePosition(self._current_path, self._position_ms, self._duration_ms)

    def shutdown(self) -> None:
        self._frame_buffer.set_shutting_down(True)
        self._persist_resume_position()
        if self._is_recording:
            self.stopRecording()
        self._poll_timer.stop()
        self._sleep_timer.stop()
        self._resume_timer.stop()
        if self._audio_bridge is not None:
            self._audio_bridge.shutdown()
        mp = self._mp
        self._mp = None
        if mp is not None:
            def _stop_worker() -> None:
                try:
                    mp.stop()
                    mp.release()
                except Exception:
                    pass
            t = threading.Thread(target=_stop_worker, daemon=True)
            t.start()
            t.join(timeout=0.8)

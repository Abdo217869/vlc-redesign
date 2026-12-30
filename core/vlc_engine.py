from __future__ import annotations

import ctypes
import os
import random
import re
import socket
import sys
import threading
import time
from collections import deque
from datetime import datetime
from pathlib import Path
from typing import Any, Optional
from urllib.parse import unquote, urlparse

from PySide6.QtCore import QObject, Property, Qt, QTimer, Signal, Slot

from core.audio_output import CHANNELS, FRAME_BYTES, SAMPLE_RATE, QtAudioBridge
from core.library_manager import AUDIO_EXTS, VIDEO_EXTS, LibraryManager, format_hms_ms
from core.settings_manager import SettingsManager
from core.subtitles_service import parse_subtitle_cues
from core.thumbnail_provider import FramePreviewExtractor
from core.video_renderer import VideoFrameBuffer


def _bootstrap_vlc_dll() -> Optional[str]:
    candidates = [os.environ.get("VLC_DIR", "")]
    if getattr(sys, "frozen", False):
        exe_dir = Path(sys.executable).resolve().parent
        candidates.append(str(exe_dir / "vlc"))
        candidates.append(str(exe_dir / "_internal" / "vlc"))
    candidates.extend([
        str(Path(__file__).resolve().parent.parent / "vlc"),
        r"C:\Program Files\VideoLAN\VLC",
        r"C:\Program Files (x86)\VideoLAN\VLC",
    ])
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
PLAYLIST_EXTS = {".m3u", ".m3u8", ".pls", ".xspf", ".cue"}
ASPECT_CYCLE = ["Default", "16:9", "4:3", "21:9", "16:10", "1:1", "Fill"]
CROP_CYCLE = ["Default", "16:9", "4:3", "1.85:1", "2.39:1", "1:1"]
ZOOM_CYCLE = [0.0, 0.25, 0.5, 1.0, 1.5, 2.0]
DEINTERLACE_CYCLE = ["off", "auto", "on"]

_NAT_SORT_RE = re.compile(r"(\d+)")


def _natural_key(text: str) -> list[Any]:
    return [int(tok) if tok.isdigit() else tok.lower() for tok in _NAT_SORT_RE.split(text)]


def _fourcc_to_str(code: int) -> str:
    if not code:
        return ""
    try:
        return int(code).to_bytes(4, "little").decode("ascii", errors="ignore").strip("\x00")
    except Exception:
        return str(code)


def _hex_color_to_int(hex_str: str, default: int = 0xFFFFFF) -> int:
    s = (hex_str or "").strip().lstrip("#")
    try:
        return int(s, 16) & 0xFFFFFF
    except Exception:
        return default


def _normalize_path_or_url(raw: str) -> tuple[str, bool]:
    if not raw:
        return "", False
    if raw.startswith("file:///"):
        decoded = unquote(urlparse(raw).path)
        if os.name == "nt" and len(decoded) > 2 and decoded[2] == ":":
            decoded = decoded[1:]
        return os.path.normpath(decoded), False
    is_net = raw.startswith((
        "http://", "https://", "rtsp://", "mms://", "udp://", "rtp://",
        "smb://", "ftp://", "dvd://", "bluray://", "cdda://", "dshow://", "screen://",
    ))
    if not is_net:
        return os.path.normpath(raw), False
    return raw, True


class VlcEngine(QObject):
    """Real libVLC playback engine exposing full media controls, tracks, EQ, chapters, titles,
    A-B loop, sleep timer, snapshots, clip recording, queue management, real PCM audio meter,
    video/audio effects, subtitle timeline, convert/save, HTTP streaming, Chromecast cast,
    Media Info, and libVLC logs to QML."""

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
    audioDevicesChanged = Signal()
    subtitleCuesChanged = Signal()
    convertChanged = Signal()
    streamChanged = Signal()
    renderersChanged = Signal()
    logsChanged = Signal()
    osdMessage = Signal(str)

    # Internal thread-safe marshalling signals
    _subitemsResolved = Signal(str, list, list)
    _renderersUpdated = Signal()

    def __init__(
        self,
        settings: SettingsManager,
        library: LibraryManager,
        frame_buffer: VideoFrameBuffer,
        preview_extractor: FramePreviewExtractor,
        i18n: Any = None,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._settings = settings
        self._library = library
        self._frame_buffer = frame_buffer
        self._preview = preview_extractor
        self._i18n = i18n

        self._inst = None
        self._mp = None
        self._rec_mp = None
        self._conv_mp = None
        self._stream_mp = None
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
        self._is_360 = False
        self._yaw = 0.0
        self._pitch = 0.0
        self._fov = 80.0
        self._duration_ms = 0
        self._position_ms = 0
        self._volume = int(self._settings.get("volume") or 85)
        self._muted = False
        self._rate = float(self._settings.get("default_speed") or 1.0)
        self._aspect_ratio = str(self._settings.get("default_aspect_ratio") or "Default")
        self._crop_geometry = str(self._settings.get("video_crop") or "Default")
        self._zoom_scale = float(self._settings.get("video_scale") or 0.0)
        self._deinterlace_mode = str(self._settings.get("deinterlace_mode") or "auto")

        # Tracks, Chapters & Titles
        self._audio_tracks: list[dict[str, Any]] = []
        self._sub_tracks: list[dict[str, Any]] = []
        self._video_tracks: list[dict[str, Any]] = []
        self._chapters: list[dict[str, Any]] = []
        self._titles: list[dict[str, Any]] = []
        self._audio_delay_ms = 0
        self._sub_delay_ms = 0
        self._sub_speed = 1.0
        self._subtitle_cues: list[dict[str, int]] = []

        # Queue
        self._queue: list[dict[str, Any]] = []
        self._queue_index = -1
        self._shuffle = False
        self._repeat_mode = 0  # 0=off, 1=all, 2=one

        # A-B loop
        self._ab_a = -1
        self._ab_b = -1

        # Sleep timer
        self._sleep_mode = "off"
        self._sleep_remaining_sec = 0

        # Recording
        self._is_recording = False
        self._record_output_path = ""
        self._record_elapsed_sec = 0
        self._thumb_captured_for = ""

        # Equalizer
        self._eq_enabled = bool(self._settings.get("eq_enabled"))
        self._eq_preset_name = str(self._settings.get("eq_preset") or "Flat")
        self._eq_preamp = float(self._settings.get("eq_preamp") or 0.0)
        self._eq_bands = list(self._settings.get("eq_bands") or [0.0] * 10)
        self._eq_presets: list[str] = []

        # Convert / Save & HTTP Streaming
        self._is_converting = False
        self._convert_progress = 0.0
        self._convert_status = ""
        self._is_streaming = False
        self._stream_url = ""

        # Chromecast / Renderers
        self._rd = None
        self._rd_items: list[Any] = []
        self._rd_lock = threading.Lock()
        self._active_renderer_name = ""

        # libVLC Log Ring Buffer (thread-safe deque, flushed periodically to UI — never emits signals from C threads)
        self._logs: deque[dict[str, str]] = deque(maxlen=600)
        self._logs_lock = threading.Lock()
        self._logs_dirty = False
        self._shutting_down = False
        self._log_cb_ref = None
        self._vsnprintf = self._load_vsnprintf()

        # Live real audio VU meter (fed from libVLC S16N PCM via QtAudioBridge)
        self._audio_level_l = 0.0
        self._audio_level_r = 0.0
        self._audio_channel_mode = str(self._settings.get("audio_channel_mode") or "stereo")
        self._audio_device_id = str(self._settings.get("audio_device_id") or "")
        self._audio_bridge: Optional[QtAudioBridge] = None
        self._use_audio_callbacks = False
        try:
            self._audio_bridge = QtAudioBridge(self)
            if self._audio_device_id:
                self._audio_bridge.set_device(self._audio_device_id)
            self._audio_bridge.set_volume(self._volume)
            self._audio_bridge.set_muted(self._muted)
            self._audio_bridge.set_channel_mode(self._audio_channel_mode)
            self._audio_bridge.levelsUpdated.connect(self._on_real_audio_levels)
        except Exception:
            self._audio_bridge = None

        self._subitemsResolved.connect(self._on_subitems_resolved, Qt.QueuedConnection)
        self._renderersUpdated.connect(self.renderersChanged.emit, Qt.QueuedConnection)

        # Debounced instance rebuild timer (400ms) for instance-level settings
        self._rebuild_timer = QTimer(self)
        self._rebuild_timer.setSingleShot(True)
        self._rebuild_timer.setInterval(400)
        self._rebuild_timer.timeout.connect(self.rebuildInstance)
        self._settings.instanceOptionChanged.connect(lambda _k: self._rebuild_timer.start())

        self._init_vlc()

        # Playback poll timer (200ms)
        self._poll_timer = QTimer(self)
        self._poll_timer.setInterval(200)
        self._poll_timer.timeout.connect(self._poll_state)
        self._poll_timer.start()

        # Sleep + recording 1-second tick
        self._sleep_timer = QTimer(self)
        self._sleep_timer.setInterval(1000)
        self._sleep_timer.timeout.connect(self._tick_second)
        self._sleep_timer.start()

        # Periodic resume save timer (every 5s)
        self._resume_timer = QTimer(self)
        self._resume_timer.setInterval(5000)
        self._resume_timer.timeout.connect(self._persist_resume_position)
        self._resume_timer.start()

    def _tr(self, key: str, fallback: str = "") -> str:
        if self._i18n is not None:
            val = self._i18n.tr(key)
            if val and val != key:
                return val
        return fallback or key

    def _load_vsnprintf(self):
        if os.name != "nt":
            return None
        for dll_name in ("ucrtbase", "msvcrt"):
            try:
                lib = ctypes.CDLL(dll_name)
                fn = lib._vsnprintf
                fn.argtypes = [ctypes.c_char_p, ctypes.c_size_t, ctypes.c_char_p, ctypes.c_void_p]
                fn.restype = ctypes.c_int
                return fn
            except Exception:
                continue
        return None

    def _build_vlc_args(self) -> list[str]:
        s = self._settings
        args = [
            "--no-video-title-show",
            "--no-osd",
            "--verbose=1",
            f"--file-caching={int(s.get('file_caching_ms') or 300)}",
            f"--network-caching={int(s.get('network_caching_ms') or 1000)}",
        ]

        # Hardware decoding & threads
        args.append("--avcodec-hw=any" if s.get("hw_decode") is not False else "--avcodec-hw=none")
        threads = int(s.get("decode_threads") or 0)
        if threads > 0:
            args.append(f"--avcodec-threads={threads}")

        # Subtitle instance options
        args.append("--sub-autodetect-file" if s.get("sub_autoload") is not False else "--no-sub-autodetect-file")
        sub_lang = str(s.get("sub_preferred_lang") or "").strip()
        if sub_lang:
            args.append(f"--sub-language={sub_lang}")
        aud_lang = str(s.get("audio_preferred_lang") or "").strip()
        if aud_lang:
            args.append(f"--audio-language={aud_lang}")

        sub_size = int(s.get("sub_font_size") or 24)
        # Map pixel-like font size to freetype relative size (larger number = smaller text in libVLC)
        rel_size = max(10, min(28, int(round(384 / max(12, sub_size)))))
        args.append(f"--freetype-rel-fontsize={rel_size}")
        args.append(f"--freetype-color={_hex_color_to_int(str(s.get('sub_color') or '#FFFFFF'))}")
        bg_op = max(0, min(255, int(round(float(s.get("sub_bg_opacity") or 0.55) * 255))))
        args.append(f"--freetype-background-opacity={bg_op}")
        args.append("--freetype-background-color=0")

        sub_enc = str(s.get("sub_encoding") or "auto").strip()
        if sub_enc and sub_enc.lower() != "auto":
            args.append(f"--subsdec-encoding={sub_enc}")
        sub_margin = int(s.get("sub_margin") or 0)
        if sub_margin != 0:
            args.append(f"--sub-margin={sub_margin}")

        # Audio output & filters
        aout = str(s.get("audio_output") or "auto").strip().lower()
        if aout.startswith("mmdevice"):
            args.append("--aout=mmdevice")
        elif aout in ("directsound", "waveout"):
            args.append(f"--aout={aout}")

        audio_filters = []
        if s.get("normalize_audio"):
            audio_filters.append("normvol")
        if s.get("audio_compressor"):
            audio_filters.append("compressor")
        if s.get("audio_spatializer"):
            audio_filters.append("spatializer")
        if audio_filters:
            args.append(f"--audio-filter={':'.join(audio_filters)}")

        args.append("--audio-time-stretch" if s.get("audio_time_stretch") is not False else "--no-audio-time-stretch")

        # Video filters (transform / sharpen)
        video_filters = []
        transform = str(s.get("video_transform") or "none").strip().lower()
        if transform in ("90", "180", "270", "hflip", "vflip"):
            video_filters.append("transform")
            args.append(f"--transform-type={transform}")
        if s.get("video_sharpen"):
            video_filters.append("sharpen")
        if video_filters:
            args.append(f"--video-filter={':'.join(video_filters)}")

        # HTTP proxy
        proxy = str(s.get("http_proxy") or "").strip()
        if proxy:
            args.append(f"--http-proxy={proxy}")

        return args

    def _init_vlc(self) -> None:
        if vlc is None:
            return
        args = self._build_vlc_args()
        self._inst = vlc.Instance(*args)

        # Capture libVLC logs cleanly into thread-safe ring buffer (zero per-line Qt signals from C threads)
        try:
            vsn = self._vsnprintf
            lvl_names = {0: "DEBUG", 2: "NOTICE", 3: "WARNING", 4: "ERROR"}

            @vlc.CallbackDecorators.LogCb
            def _log_cb(data, level, ctx, fmt, va_args):
                if self._shutting_down:
                    return
                try:
                    msg = ""
                    if fmt and vsn is not None and va_args:
                        buf = ctypes.create_string_buffer(512)
                        n = vsn(buf, 511, fmt, va_args)
                        if n >= 0:
                            msg = buf.value.decode("utf-8", errors="ignore")
                    if not msg and fmt:
                        msg = fmt.decode("utf-8", errors="ignore") if isinstance(fmt, bytes) else str(fmt)
                    entry = {
                        "time": datetime.now().strftime("%H:%M:%S"),
                        "level": lvl_names.get(int(level), "INFO"),
                        "level_num": int(level),
                        "module": "vlc",
                        "message": msg.strip(),
                    }
                    with self._logs_lock:
                        self._logs.append(entry)
                        self._logs_dirty = True
                except Exception:
                    pass

            self._log_cb_ref = _log_cb
            self._inst.log_set(_log_cb, None)
        except Exception:
            self._log_cb_ref = None

        self._mp = self._inst.media_player_new()
        self._mp.audio_set_volume(self._volume)

        # Register RV32 video callbacks into VideoFrameBuffer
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
        self.stateChanged.emit()
        self.audioDevicesChanged.emit()

    @Slot()
    def rebuildInstance(self) -> None:
        """Recreate libVLC instance to apply instance-level settings seamlessly."""
        if vlc is None:
            return
        saved_path = self._current_path
        saved_pos = self._position_ms
        was_playing = self._is_playing
        had_media = self._has_media

        if self._audio_bridge is not None:
            self._audio_bridge.on_flush()

        old_mp = self._mp
        old_inst = self._inst
        self._mp = None
        self._inst = None
        self._frame_buffer.set_shutting_down(True)

        if old_mp is not None:
            def _release_old() -> None:
                try:
                    old_mp.stop()
                    old_mp.release()
                except Exception:
                    pass
                try:
                    if old_inst is not None:
                        old_inst.log_unset()
                        old_inst.release()
                except Exception:
                    pass
            t = threading.Thread(target=_release_old, daemon=True)
            t.start()
            t.join(timeout=1.0)

        self._frame_buffer.set_shutting_down(False)
        self._init_vlc()

        if had_media and saved_path and self._mp is not None:
            self._load_media(saved_path, add_to_queue=False, resume_override_ms=saved_pos, auto_pause=not was_playing)

    @Slot(dict)
    def _append_log_entry(self, entry: dict[str, str]) -> None:
        self._logs.append(entry)
        self.logsChanged.emit()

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

    @Property(bool, notify=mediaChanged)
    def is360Video(self) -> bool:
        return self._is_360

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

    @Property(str, notify=stateChanged)
    def cropGeometry(self) -> str:
        return self._crop_geometry

    @Property(float, notify=stateChanged)
    def zoomScale(self) -> float:
        return self._zoom_scale

    @Property(str, notify=stateChanged)
    def deinterlaceMode(self) -> str:
        return self._deinterlace_mode

    @Property("QVariantList", notify=tracksChanged)
    def audioTracks(self) -> list[dict[str, Any]]:
        return self._audio_tracks

    @Property("QVariantList", notify=tracksChanged)
    def subtitleTracks(self) -> list[dict[str, Any]]:
        return self._sub_tracks

    @Property("QVariantList", notify=tracksChanged)
    def videoTracks(self) -> list[dict[str, Any]]:
        return self._video_tracks

    @Property(int, notify=tracksChanged)
    def audioDelayMs(self) -> int:
        return self._audio_delay_ms

    @Property(int, notify=tracksChanged)
    def subtitleDelayMs(self) -> int:
        return self._sub_delay_ms

    @Property(float, notify=tracksChanged)
    def subtitleSpeed(self) -> float:
        return self._sub_speed

    @Property("QVariantList", notify=subtitleCuesChanged)
    def subtitleCues(self) -> list[dict[str, int]]:
        return self._subtitle_cues

    @Property("QVariantList", notify=chaptersChanged)
    def chapters(self) -> list[dict[str, Any]]:
        return self._chapters

    @Property("QVariantList", notify=chaptersChanged)
    def titles(self) -> list[dict[str, Any]]:
        return self._titles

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

    @Property(str, notify=recordingChanged)
    def recordingElapsedText(self) -> str:
        m, s = divmod(self._record_elapsed_sec, 60)
        return f"{m:02d}:{s:02d}"

    @Property(bool, notify=equalizerChanged)
    def eqEnabled(self) -> bool:
        return self._eq_enabled

    @Property(str, notify=equalizerChanged)
    def eqPresetName(self) -> str:
        return self._eq_preset_name

    @Property(int, notify=equalizerChanged)
    def eqPresetIndex(self) -> int:
        try:
            return self._eq_presets.index(self._eq_preset_name)
        except ValueError:
            return 0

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

    @Property(bool, notify=stateChanged)
    def hasRealAudioMeter(self) -> bool:
        return self._use_audio_callbacks

    @Property("QVariantList", notify=audioDevicesChanged)
    def audioDevices(self) -> list[dict[str, Any]]:
        if self._use_audio_callbacks and self._audio_bridge is not None:
            return self._audio_bridge.list_devices()
        # Native libVLC audio device enumeration when using --aout
        out = [{"id": "", "name": "System Default", "active": self._audio_device_id == ""}]
        if self._mp is not None:
            try:
                mods = self._mp.audio_output_device_enum()
                curr = mods
                while curr:
                    dev = curr.contents
                    did = dev.device.decode("utf-8", errors="ignore") if dev.device else ""
                    desc = dev.description.decode("utf-8", errors="ignore") if dev.description else did
                    out.append({"id": did, "name": desc, "active": did == self._audio_device_id})
                    curr = dev.next
                if mods:
                    vlc.libvlc_audio_output_device_list_release(mods)
            except Exception:
                pass
        return out

    @Property(str, notify=audioDevicesChanged)
    def audioChannelMode(self) -> str:
        return self._audio_channel_mode

    @Property(bool, notify=convertChanged)
    def isConverting(self) -> bool:
        return self._is_converting

    @Property(float, notify=convertChanged)
    def convertProgress(self) -> float:
        return self._convert_progress

    @Property(str, notify=convertChanged)
    def convertStatus(self) -> str:
        return self._convert_status

    @Property(bool, notify=streamChanged)
    def isStreaming(self) -> bool:
        return self._is_streaming

    @Property(str, notify=streamChanged)
    def streamUrl(self) -> str:
        return self._stream_url

    @Property("QVariantList", notify=renderersChanged)
    def renderers(self) -> list[dict[str, Any]]:
        with self._rd_lock:
            out = []
            for idx, item in enumerate(self._rd_items):
                try:
                    name = item.name() or f"Renderer {idx + 1}"
                    rtype = item.type() or "chromecast"
                except Exception:
                    name, rtype = f"Renderer {idx + 1}", "cast"
                out.append({
                    "index": idx,
                    "name": name,
                    "type": rtype,
                    "active": name == self._active_renderer_name,
                })
            return out

    @Property(str, notify=renderersChanged)
    def activeRendererName(self) -> str:
        return self._active_renderer_name

    @Property("QVariantList", notify=logsChanged)
    def vlcLogs(self) -> list[dict[str, str]]:
        with self._logs_lock:
            return list(self._logs)

    # --- Core Playback & Source Opening ---
    @Slot(str)
    def openMedia(self, path_or_url: str) -> None:
        norm, is_net = _normalize_path_or_url(path_or_url)
        if not norm:
            return
        # Folder dropped or opened -> recursively add all media sorted naturally
        if not is_net and os.path.isdir(norm):
            found = []
            for dp, _, fns in os.walk(norm):
                for fn in fns:
                    if os.path.splitext(fn)[1].lower() in (VIDEO_EXTS | AUDIO_EXTS):
                        found.append(os.path.join(dp, fn))
            found.sort(key=_natural_key)
            if found:
                self.playList(found, 0)
            return

        # Playlist files (.m3u/.m3u8/.pls/.xspf/.cue) or URLs with subitems (YouTube, radio .pls)
        ext = Path(norm).suffix.lower() if not is_net else Path(urlparse(norm).path).suffix.lower()
        if ext in PLAYLIST_EXTS or (is_net and any(h in norm.lower() for h in ("youtube.com/", "youtu.be/", ".pls", ".m3u"))):
            self._resolve_and_open_subitems(norm)
            return

        self._load_media(norm, add_to_queue=True)

    @Slot("QVariantList")
    def openDroppedUrls(self, urls: list[str]) -> None:
        if hasattr(urls, "toVariant"):
            urls = urls.toVariant()
        media_paths: list[str] = []
        for u in urls or []:
            norm, is_net = _normalize_path_or_url(str(u))
            if not norm:
                continue
            low = norm.lower()
            if low.endswith((".srt", ".vtt", ".ass", ".ssa", ".sub")):
                self.addSubtitleFile(norm)
            elif not is_net and os.path.isdir(norm):
                for dp, _, fns in os.walk(norm):
                    for fn in fns:
                        if os.path.splitext(fn)[1].lower() in (VIDEO_EXTS | AUDIO_EXTS):
                            media_paths.append(os.path.join(dp, fn))
            else:
                media_paths.append(norm)
        media_paths.sort(key=_natural_key)
        if len(media_paths) == 1:
            self.openMedia(media_paths[0])
        elif len(media_paths) > 1:
            self.playList(media_paths, 0)

    def _parse_local_playlist_file(self, path: str) -> list[str]:
        """Fast, reliable local parser for .m3u, .m3u8, .pls, .xspf playlists."""
        p = Path(path)
        if not p.is_file():
            return []
        ext = p.suffix.lower()
        base_dir = p.parent
        entries: list[str] = []
        try:
            raw = p.read_text(encoding="utf-8-sig", errors="ignore")
            if ext in (".m3u", ".m3u8"):
                for line in raw.splitlines():
                    line = line.strip()
                    if not line or line.startswith("#"):
                        continue
                    if line.startswith(("http://", "https://", "rtsp://", "file:///")):
                        entries.append(line)
                    else:
                        cand = Path(line)
                        if not cand.is_absolute():
                            cand = base_dir / cand
                        entries.append(str(cand))
            elif ext == ".pls":
                for line in raw.splitlines():
                    if line.strip().lower().startswith("file") and "=" in line:
                        val = line.split("=", 1)[1].strip()
                        if val:
                            entries.append(val)
            elif ext == ".xspf":
                import xml.etree.ElementTree as ET
                root = ET.fromstring(raw.encode("utf-8"))
                for elem in root.iter():
                    if elem.tag.split("}")[-1] == "location" and elem.text:
                        loc = elem.text.strip()
                        norm, _ = _normalize_path_or_url(loc)
                        if norm:
                            entries.append(norm)
        except Exception:
            pass
        return entries

    def _resolve_and_open_subitems(self, source: str) -> None:
        """Parse playlists (.m3u/.pls/.xspf/.cue) or URLs (YouTube) and expand into queue."""
        if not source.startswith(("http://", "https://", "rtsp://")):
            local_entries = self._parse_local_playlist_file(source)
            if local_entries:
                self.playList(local_entries, 0)
                return

        if self._inst is None or vlc is None:
            self._load_media(source, add_to_queue=True)
            return

        def _worker() -> None:
            resolved: list[str] = []
            extra_opts: list[str] = []
            try:
                m = self._inst.media_new(source)
                flag = vlc.MediaParseFlag.network if source.startswith(("http://", "https://")) else vlc.MediaParseFlag.local
                m.parse_with_options(flag, 5000)
                waited = 0.0
                while waited < 4.0:
                    st = m.get_parsed_status()
                    if st in (vlc.MediaParsedStatus.done, vlc.MediaParsedStatus.failed, vlc.MediaParsedStatus.timeout):
                        break
                    time.sleep(0.1)
                    waited += 0.1
                subs = m.subitems()
                if subs is not None:
                    subs.lock()
                    try:
                        for i in range(subs.count()):
                            sub_m = subs.item_at_index(i)
                            if sub_m is not None:
                                mrl = sub_m.get_mrl()
                                if mrl:
                                    resolved.append(mrl)
                    finally:
                        subs.unlock()
                # If libVLC's bundled lua couldn't resolve YouTube/web URL, resolve via yt-dlp
                if not resolved and source.startswith(("http://", "https://")) and any(h in source.lower() for h in ("youtube.com/", "youtu.be/")):
                    try:
                        import yt_dlp  # type: ignore
                        opts = {
                            "quiet": True,
                            "no_warnings": True,
                            "skip_download": True,
                            "noplaylist": True,
                            "ignore_no_formats_error": True,
                            "js_runtimes": {"node": {}},
                        }
                        with yt_dlp.YoutubeDL(opts) as ydl:
                            info_d = ydl.extract_info(source, download=False)
                            fmts = (info_d or {}).get("formats") or []
                            combined = [
                                f for f in fmts
                                if f.get("url") and f.get("protocol") in ("https", "http")
                                and f.get("vcodec") not in (None, "none")
                                and f.get("acodec") not in (None, "none")
                            ]
                            if combined:
                                resolved.append(str(combined[-1]["url"]))
                            else:
                                vids = [
                                    f for f in fmts
                                    if f.get("url") and f.get("protocol") in ("https", "http")
                                    and f.get("vcodec") not in (None, "none")
                                    and (f.get("height") or 0) <= 1080
                                ]
                                # Prefer H.264 (avc1) or VP9 over AV1 for fast instant libVLC playback
                                preferred_vids = [f for f in vids if str(f.get("vcodec", "")).startswith(("avc1", "vp9", "vp09"))] or vids
                                auds = [
                                    f for f in fmts
                                    if f.get("url") and f.get("protocol") in ("https", "http")
                                    and f.get("acodec") not in (None, "none")
                                    and f.get("vcodec") in (None, "none")
                                ]
                                if preferred_vids:
                                    chosen = preferred_vids[-1]
                                    resolved.append(str(chosen["url"]))
                                    ua = (chosen.get("http_headers") or {}).get("User-Agent")
                                    if ua:
                                        extra_opts.append(f":http-user-agent={ua}")
                                    if auds:
                                        extra_opts.append(f":input-slave={auds[-1]['url']}")
                    except Exception:
                        pass
            except Exception:
                pass
            self._subitemsResolved.emit(source, resolved, extra_opts)

        threading.Thread(target=_worker, daemon=True).start()

    @Slot(str, list, list)
    def _on_subitems_resolved(self, source: str, subitems: list[str], extra_opts: list[str]) -> None:
        if len(subitems) == 1 and extra_opts:
            self._load_media(subitems[0], add_to_queue=True, extra_options=extra_opts)
        elif subitems:
            self.playList(subitems, 0)
        else:
            self._load_media(source, add_to_queue=True)

    @Slot(str, str)
    def openDisc(self, disc_type: str, drive_letter: str) -> None:
        """Open DVD, Blu-ray, or Audio CD via libVLC MRL."""
        drv = (drive_letter or "D:").strip().rstrip("\\/")
        if not drv.endswith(":"):
            drv += ":"
        scheme = {"dvd": "dvd:///", "bluray": "bluray:///", "cdda": "cdda:///"}.get(disc_type.lower(), "dvd:///")
        mrl = f"{scheme}{drv}/"
        self._load_media(mrl, add_to_queue=True)

    @Slot(str, str, int)
    def openCaptureDevice(self, mode: str, video_dev: str = "", fps: int = 25) -> None:
        """Open DirectShow camera/mic (dshow://) or desktop capture (screen://)."""
        if self._mp is None or self._inst is None:
            return
        if mode == "screen":
            mrl = "screen://"
            opts = [f":screen-fps={max(5, min(60, int(fps)))}"]
        else:
            mrl = "dshow://"
            opts = []
            if video_dev.strip():
                opts.append(f":dshow-vdev={video_dev.strip()}")
        self._load_media(mrl, add_to_queue=True, extra_options=opts)

    @Slot(str)
    def navigateDvd(self, direction: str) -> None:
        if self._mp is None or vlc is None:
            return
        nav_map = {
            "up": vlc.NavigationMode.up,
            "down": vlc.NavigationMode.down,
            "left": vlc.NavigationMode.left,
            "right": vlc.NavigationMode.right,
            "activate": vlc.NavigationMode.activate,
        }
        mode = nav_map.get(direction.lower())
        if mode is not None:
            try:
                self._mp.navigate(mode)
            except Exception:
                pass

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
        norm, is_net = _normalize_path_or_url(path_or_url)
        title = norm.split("/")[-1] if is_net else Path(norm).stem
        ext = Path(norm).suffix.lower() if not is_net else ""
        return {
            "path": norm,
            "title": title or norm,
            "media_type": "audio" if ext in AUDIO_EXTS else "video",
        }

    def _load_media(
        self,
        path_or_url: str,
        add_to_queue: bool = True,
        resume_override_ms: int = -1,
        auto_pause: bool = False,
        extra_options: list[str] | None = None,
    ) -> None:
        if not path_or_url or self._mp is None or self._inst is None:
            return
        self._persist_resume_position()
        if self._is_recording:
            self.stopRecording()
        if self._audio_bridge is not None:
            self._audio_bridge.on_flush()

        path_or_url, is_net = _normalize_path_or_url(path_or_url)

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
        self._subtitle_cues = []
        self.subtitleCuesChanged.emit()
        self._is_360 = False
        self._yaw = 0.0
        self._pitch = 0.0
        self._fov = 80.0

        media = self._inst.media_new(path_or_url)
        if is_net:
            caching = int(self._settings.get("network_caching_ms") or 1000)
            media.add_option(f":network-caching={caching}")
        for opt in extra_options or []:
            media.add_option(opt)

        self._mp.set_media(media)
        self._mp.play()
        self._mp.set_rate(self._rate)
        if not self._use_audio_callbacks:
            self._mp.audio_set_volume(0 if self._muted else self._volume)
        if auto_pause:
            QTimer.singleShot(200, self.pause)

        self._current_path = path_or_url
        self._has_media = True
        self._is_playing = not auto_pause
        ext = Path(path_or_url).suffix.lower() if not is_net else ""
        # Initial hint; refined immediately after tracks load using mp.video_get_track_count()
        self._is_audio_only = ext in AUDIO_EXTS

        self._current_title = path_or_url.split("/")[-1] if is_net else Path(path_or_url).stem
        self._current_artist = ""
        self._current_album = ""
        self._current_cover_url = ""
        if not is_net and os.path.isfile(path_or_url):
            self._library.upsertMediaFile(path_or_url)
            for item in (self._library.songs if self._is_audio_only else self._library.videos):
                if os.path.normpath(item["path"]) == path_or_url:
                    self._current_title = item.get("title") or self._current_title
                    self._current_artist = item.get("artist") or ""
                    self._current_album = item.get("album") or ""
                    self._current_cover_url = item.get("thumb_url") or ""
                    break
            # Check for matching sidecar .srt/.vtt for subtitle timeline on seekbar
            self._load_sidecar_subtitle_timeline(path_or_url)

        self._preview.set_media(path_or_url)
        self.mediaChanged.emit()
        self.stateChanged.emit()

        # Resume position
        if resume_override_ms > 0:
            QTimer.singleShot(550, lambda p=resume_override_ms: self._apply_resume(p, silent=True))
        else:
            resume_mode = str(self._settings.get("resume_behavior") or "always")
            if not is_net and self._settings.get("remember_position") and resume_mode != "never":
                saved_pos = self._library.getResumePosition(path_or_url)
                if saved_pos > 4000:
                    QTimer.singleShot(650, lambda p=saved_pos: self._apply_resume(p))

        # Apply all per-media options once playback initializes
        QTimer.singleShot(600, self._refresh_tracks_and_chapters)
        QTimer.singleShot(800, self._apply_per_media_settings)

        # Record in history (preserving saved resume position)
        self._library.recordPlaybackState(
            path_or_url,
            self._library.getResumePosition(path_or_url) if not is_net else 0,
            0,
            save_history=bool(self._settings.get("save_history")),
            remember_position=bool(self._settings.get("remember_position")),
        )

    def _load_sidecar_subtitle_timeline(self, video_path: str) -> None:
        vp = Path(video_path)
        for ext in (".srt", ".vtt"):
            cand = vp.with_suffix(ext)
            if cand.is_file():
                self._subtitle_cues = parse_subtitle_cues(str(cand))
                self.subtitleCuesChanged.emit()
                return

    def _apply_per_media_settings(self) -> None:
        self._apply_video_adjustments()
        self._apply_deinterlace()
        self._apply_crop_and_scale()
        if self._eq_enabled:
            self._apply_equalizer()
        if self._mp is not None:
            if self._audio_delay_ms != 0:
                self._mp.audio_set_delay(self._audio_delay_ms * 1000)
            if self._sub_delay_ms != 0:
                self._mp.video_set_spu_delay(self._sub_delay_ms * 1000)
            if not self._use_audio_callbacks:
                self._apply_native_channel_mode()

    def _apply_resume(self, pos_ms: int, silent: bool = False) -> None:
        if self._mp is not None and self._has_media:
            self._mp.set_time(int(pos_ms))
            if not silent:
                self.osdMessage.emit(f"{self._tr('resume_prompt', 'Resumed from')} {format_hms_ms(pos_ms)}")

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
        # Sync clip recording pause state with main player
        if self._is_recording and self._rec_mp is not None:
            try:
                self._rec_mp.set_pause(0 if self._is_playing else 1)
            except Exception:
                pass
        self.stateChanged.emit()

    @Slot()
    def nextFrame(self) -> None:
        """Frame-by-frame advance (VLC key E)."""
        if self._mp is not None and self._has_media:
            try:
                self._mp.next_frame()
                self._is_playing = False
                self.stateChanged.emit()
                self.osdMessage.emit(self._tr("osd_next_frame", "Next Frame"))
            except Exception:
                pass

    @Slot()
    def pause(self) -> None:
        if self._mp is not None and self._is_playing:
            self._mp.set_pause(1)
            self._is_playing = False
            if self._is_recording and self._rec_mp is not None:
                try:
                    self._rec_mp.set_pause(1)
                except Exception:
                    pass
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
        self.seekMs(int(ratio * self._duration_ms))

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
        # On seek while recording, split cleanly into a new clip starting at the new timestamp
        if self._is_recording:
            self.stopRecording()
            self.startRecording()

    @Slot(str)
    def jumpToTimeText(self, hms: str) -> None:
        """Jump to HH:MM:SS or MM:SS or seconds."""
        parts = [p.strip() for p in (hms or "").split(":") if p.strip()]
        try:
            nums = [int(p) for p in parts]
            if len(nums) == 3:
                ms = (nums[0] * 3600 + nums[1] * 60 + nums[2]) * 1000
            elif len(nums) == 2:
                ms = (nums[0] * 60 + nums[1]) * 1000
            elif len(nums) == 1:
                ms = nums[0] * 1000
            else:
                return
            self.seekMs(ms)
            self.osdMessage.emit(f"{self._tr('jump_to_time', 'Jump to')} {format_hms_ms(ms)}")
        except Exception:
            pass

    @Slot(int)
    def skipSeconds(self, delta_sec: int) -> None:
        if not self._has_media:
            return
        self.seekMs(self._position_ms + int(delta_sec) * 1000)
        sign = "+" if delta_sec > 0 else ""
        self.osdMessage.emit(f"{sign}{delta_sec}s")

    @Slot()
    def showTimeOsd(self) -> None:
        if self._has_media:
            self.osdMessage.emit(f"{self.positionText} / {self.durationText}")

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
        self.osdMessage.emit(
            self._tr("osd_muted", "Muted") if self._muted else f"{self._tr('volume', 'Volume')} {self._volume}%"
        )

    @Slot(float)
    def setPlaybackRate(self, rate: float) -> None:
        self._rate = round(max(0.25, min(4.0, float(rate))), 2)
        if self._mp is not None:
            self._mp.set_rate(self._rate)
        self.rateChanged.emit()
        self.osdMessage.emit(f"{self._tr('speed', 'Speed')} {self._rate}x")

    @Slot(float)
    def adjustPlaybackRate(self, delta: float) -> None:
        self.setPlaybackRate(self._rate + delta)

    # --- Video Effects, Aspect, Crop, Zoom, Deinterlace, 360°, Teletext ---
    @Slot(str)
    def setAspectRatio(self, ratio: str) -> None:
        self._aspect_ratio = ratio
        self._settings.set("default_aspect_ratio", ratio)
        self.stateChanged.emit()
        self.osdMessage.emit(f"{self._tr('aspect_ratio', 'Aspect')}: {ratio}")

    @Slot()
    def cycleAspectRatio(self) -> None:
        idx = ASPECT_CYCLE.index(self._aspect_ratio) if self._aspect_ratio in ASPECT_CYCLE else 0
        self.setAspectRatio(ASPECT_CYCLE[(idx + 1) % len(ASPECT_CYCLE)])

    @Slot(str)
    def setCropGeometry(self, crop: str) -> None:
        self._crop_geometry = crop or "Default"
        self._settings.set("video_crop", self._crop_geometry)
        self._apply_crop_and_scale()
        self.stateChanged.emit()
        self.osdMessage.emit(f"{self._tr('video_crop', 'Crop')}: {self._crop_geometry}")

    @Slot()
    def cycleCrop(self) -> None:
        idx = CROP_CYCLE.index(self._crop_geometry) if self._crop_geometry in CROP_CYCLE else 0
        self.setCropGeometry(CROP_CYCLE[(idx + 1) % len(CROP_CYCLE)])

    @Slot(float)
    def setZoomScale(self, scale: float) -> None:
        self._zoom_scale = max(0.0, min(4.0, float(scale)))
        self._settings.set("video_scale", self._zoom_scale)
        self._apply_crop_and_scale()
        self.stateChanged.emit()
        lbl = "Fit" if self._zoom_scale == 0.0 else f"{self._zoom_scale:.2f}x"
        self.osdMessage.emit(f"{self._tr('video_zoom', 'Zoom')}: {lbl}")

    @Slot()
    def cycleZoom(self) -> None:
        try:
            idx = min(range(len(ZOOM_CYCLE)), key=lambda i: abs(ZOOM_CYCLE[i] - self._zoom_scale))
        except Exception:
            idx = 0
        self.setZoomScale(ZOOM_CYCLE[(idx + 1) % len(ZOOM_CYCLE)])

    def _apply_crop_and_scale(self) -> None:
        if self._mp is None or not self._has_media:
            return
        try:
            geom = None if self._crop_geometry in ("", "Default") else self._crop_geometry
            self._mp.video_set_crop_geometry(geom)
        except Exception:
            pass
        try:
            self._mp.video_set_scale(self._zoom_scale)
        except Exception:
            pass

    @Slot(str)
    def setDeinterlaceMode(self, mode: str) -> None:
        self._deinterlace_mode = mode if mode in ("off", "auto", "on") else "auto"
        self._settings.set("deinterlace_mode", self._deinterlace_mode)
        self._apply_deinterlace()
        self.stateChanged.emit()
        self.osdMessage.emit(f"{self._tr('set_deinterlace', 'Deinterlace')}: {self._deinterlace_mode}")

    @Slot()
    def cycleDeinterlace(self) -> None:
        idx = DEINTERLACE_CYCLE.index(self._deinterlace_mode) if self._deinterlace_mode in DEINTERLACE_CYCLE else 0
        self.setDeinterlaceMode(DEINTERLACE_CYCLE[(idx + 1) % len(DEINTERLACE_CYCLE)])

    def _apply_deinterlace(self) -> None:
        if self._mp is None or not self._has_media:
            return
        try:
            filt = str(self._settings.get("deinterlace_filter") or "yadif")
            if self._deinterlace_mode == "off":
                self._mp.video_set_deinterlace(None)
            elif self._deinterlace_mode == "on":
                self._mp.video_set_deinterlace(filt)
            else:
                self._mp.video_set_deinterlace("blend")
        except Exception:
            pass

    @Slot(int)
    def setTeletextPage(self, page: int) -> None:
        if self._mp is not None and self._has_media:
            try:
                self._mp.video_set_teletext(int(page))
                self.osdMessage.emit(f"Teletext: {page}")
            except Exception:
                pass

    @Slot(float, float, float)
    def updateViewpoint360(self, delta_yaw: float, delta_pitch: float, delta_fov: float = 0.0) -> None:
        if self._mp is None or vlc is None or not self._is_360:
            return
        try:
            self._yaw = (self._yaw + delta_yaw) % 360.0
            self._pitch = max(-85.0, min(85.0, self._pitch + delta_pitch))
            self._fov = max(30.0, min(120.0, self._fov + delta_fov))
            vp = vlc.libvlc_video_new_viewpoint()
            if vp:
                vp.contents.yaw = self._yaw
                vp.contents.pitch = self._pitch
                vp.contents.roll = 0.0
                vp.contents.field_of_view = self._fov
                self._mp.video_update_viewpoint(vp, True)
        except Exception:
            pass

    # --- Audio Device & Stereo Channel Mode ---
    @Slot(str)
    def setAudioDevice(self, device_id: str) -> None:
        self._audio_device_id = device_id or ""
        self._settings.set("audio_device_id", self._audio_device_id)
        if self._use_audio_callbacks and self._audio_bridge is not None:
            self._audio_bridge.set_device(self._audio_device_id)
        elif self._mp is not None:
            try:
                self._mp.audio_output_device_set(None, self._audio_device_id or None)
            except Exception:
                pass
        self.audioDevicesChanged.emit()

    @Slot(str)
    def setAudioChannelMode(self, mode: str) -> None:
        self._audio_channel_mode = mode or "stereo"
        self._settings.set("audio_channel_mode", self._audio_channel_mode)
        if self._audio_bridge is not None:
            self._audio_bridge.set_channel_mode(self._audio_channel_mode)
        if not self._use_audio_callbacks:
            self._apply_native_channel_mode()
        self.audioDevicesChanged.emit()

    def _apply_native_channel_mode(self) -> None:
        if self._mp is None or vlc is None:
            return
        cmap = {
            "stereo": vlc.AudioOutputChannel.Stereo,
            "reverse": vlc.AudioOutputChannel.RStereo,
            "left": vlc.AudioOutputChannel.Left,
            "right": vlc.AudioOutputChannel.Right,
            "dolby": vlc.AudioOutputChannel.Dolbys,
            "mono": vlc.AudioOutputChannel.Left,
        }
        try:
            self._mp.audio_set_channel(cmap.get(self._audio_channel_mode, vlc.AudioOutputChannel.Stereo))
        except Exception:
            pass

    # --- Audio, Video & Subtitle Tracks + Real Chapters & Titles ---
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

        # Real audio-only detection from actual media tracks (not just extension!)
        try:
            vcount = self._mp.video_get_track_count()
            acount = self._mp.audio_get_track_count()
            if vcount >= 0:
                audio_only_now = (vcount == 0) and (acount > 0 or self._is_audio_only)
                if audio_only_now != self._is_audio_only:
                    self._is_audio_only = audio_only_now
                    self.mediaChanged.emit()
        except Exception:
            pass

        # Detect 360° projection from media tracks
        # Note: python-vlc defines MediaTrack audio/video/subtitle as sequential struct fields
        # instead of a C union, so the real union pointer for ALL track types is stored at tr.audio.
        try:
            m = self._mp.get_media()
            if m is not None:
                is_360_now = False
                for tr in (m.tracks_get() or []):
                    if tr.type == vlc.TrackType.video and tr.audio:
                        v = ctypes.cast(tr.audio, ctypes.POINTER(vlc.VideoTrack)).contents
                        if int(getattr(v, "projection", 0)) != 0:
                            is_360_now = True
                if is_360_now != self._is_360:
                    self._is_360 = is_360_now
                    self.mediaChanged.emit()
        except Exception:
            pass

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

        # Real Titles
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
        self.osdMessage.emit(f"{self._tr('audio_track', 'Audio')}: {name}")

    @Slot(int)
    def setSubtitleTrack(self, track_id: int) -> None:
        if self._mp is not None:
            self._mp.video_set_spu(int(track_id))
            self._refresh_tracks_and_chapters()

    @Slot(int)
    def cycleSubtitleTrack(self, step: int = 1) -> None:
        if not self._sub_tracks:
            return
        ids = [t["id"] for t in self._sub_tracks]
        curr = self._mp.video_get_spu() if self._mp else -1
        nxt = ids[(ids.index(curr) + step) % len(ids)] if curr in ids else ids[0]
        self.setSubtitleTrack(nxt)
        name = next((t["name"] for t in self._sub_tracks if t["id"] == nxt), str(nxt))
        self.osdMessage.emit(f"{self._tr('subtitles', 'Subtitles')}: {name}")

    @Slot(int)
    def setVideoTrack(self, track_id: int) -> None:
        if self._mp is not None:
            self._mp.video_set_track(int(track_id))
            self._refresh_tracks_and_chapters()

    @Slot(str)
    def addSubtitleFile(self, file_path: str) -> None:
        if not file_path or self._mp is None:
            return
        norm, _ = _normalize_path_or_url(file_path)
        if os.path.isfile(norm):
            uri = Path(norm).as_uri()
            try:
                self._mp.add_slave(vlc.MediaSlaveType.subtitle, uri, True)
            except Exception:
                self._mp.video_set_subtitle_file(norm)
            self._subtitle_cues = parse_subtitle_cues(norm)
            self.subtitleCuesChanged.emit()
            QTimer.singleShot(300, self._refresh_tracks_and_chapters)
            self.osdMessage.emit(f"{self._tr('osd_sub_loaded', 'Subtitle loaded')}: {Path(norm).name}")

    @Slot(int)
    def setAudioDelayMs(self, delay_ms: int) -> None:
        self._audio_delay_ms = int(delay_ms)
        if self._mp is not None:
            self._mp.audio_set_delay(self._audio_delay_ms * 1000)
        self.tracksChanged.emit()
        self.osdMessage.emit(f"{self._tr('audio_delay', 'Audio delay')}: {self._audio_delay_ms} ms")

    @Slot(int)
    def adjustAudioDelayMs(self, delta_ms: int) -> None:
        self.setAudioDelayMs(self._audio_delay_ms + int(delta_ms))

    @Slot(int)
    def setSubtitleDelayMs(self, delay_ms: int) -> None:
        self._sub_delay_ms = int(delay_ms)
        if self._mp is not None:
            self._mp.video_set_spu_delay(self._sub_delay_ms * 1000)
        self.tracksChanged.emit()
        self.osdMessage.emit(f"{self._tr('subtitle_delay', 'Subtitle delay')}: {self._sub_delay_ms} ms")

    @Slot(int)
    def adjustSubtitleDelayMs(self, delta_ms: int) -> None:
        self.setSubtitleDelayMs(self._sub_delay_ms + int(delta_ms))

    @Slot(float)
    def setSubtitleSpeed(self, fps_factor: float) -> None:
        self._sub_speed = round(max(0.5, min(2.0, float(fps_factor))), 2)
        self.tracksChanged.emit()

    @Slot()
    def resetTrackSync(self) -> None:
        self.setAudioDelayMs(0)
        self.setSubtitleDelayMs(0)
        self.setSubtitleSpeed(1.0)

    @Slot(int)
    def setChapter(self, index: int) -> None:
        if self._mp is not None:
            self._mp.set_chapter(int(index))
            self._refresh_tracks_and_chapters()

    @Slot(int)
    def setTitle(self, index: int) -> None:
        if self._mp is not None:
            self._mp.set_title(int(index))
            self._refresh_tracks_and_chapters()

    # --- Queue Management ---
    @Slot(str)
    def addToQueue(self, path_or_url: str) -> None:
        if not path_or_url:
            return
        self._queue.append(self._make_queue_entry(path_or_url))
        self.queueChanged.emit()
        self.osdMessage.emit(self._tr("osd_added_queue", "Added to queue"))

    @Slot(str)
    def playNextInQueue(self, path_or_url: str) -> None:
        if not path_or_url:
            return
        ins = max(0, self._queue_index + 1)
        self._queue.insert(ins, self._make_queue_entry(path_or_url))
        self.queueChanged.emit()
        self.osdMessage.emit(self._tr("play_next", "Queued to play next"))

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
            self.osdMessage.emit(f"{self._tr('ab_set_a', 'Point A')}: {format_hms_ms(self._ab_a)}")
        elif self._ab_b < 0:
            if self._position_ms > self._ab_a + 300:
                self._ab_b = self._position_ms
                self.osdMessage.emit(
                    f"{self._tr('ab_loop', 'A-B Loop')}: {format_hms_ms(self._ab_a)} - {format_hms_ms(self._ab_b)}"
                )
            else:
                self._ab_a = self._position_ms
        else:
            self._ab_a = -1
            self._ab_b = -1
            self.osdMessage.emit(self._tr("ab_clear", "A-B Loop Cleared"))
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
            self.osdMessage.emit(f"{self._tr('sleep_timer', 'Sleep Timer')}: {self._tr('sleep_off', 'Off')}")
        else:
            self._sleep_mode = "minutes"
            self._sleep_remaining_sec = int(minutes) * 60
            self.osdMessage.emit(f"{self._tr('sleep_timer', 'Sleep Timer')}: {minutes} {self._tr('sleep_min', 'min')}")
        self.sleepTimerChanged.emit()

    @Slot()
    def setSleepEndOfTrack(self) -> None:
        self._sleep_mode = "end_track"
        self._sleep_remaining_sec = 0
        self.osdMessage.emit(f"{self._tr('sleep_timer', 'Sleep Timer')}: {self._tr('sleep_end_track', 'End of media')}")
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
            idx = int(preset_idx)
            eq = vlc.libvlc_audio_equalizer_new_from_preset(idx)
            self._eq_preamp = float(vlc.libvlc_audio_equalizer_get_preamp(eq))
            self._eq_bands = [float(vlc.libvlc_audio_equalizer_get_amp_at_index(eq, i)) for i in range(10)]
            vlc.libvlc_audio_equalizer_release(eq)
            if 0 <= idx < len(self._eq_presets):
                self._eq_preset_name = self._eq_presets[idx]
            self._eq_enabled = True
            self._settings.set("eq_enabled", True)
            self._settings.set("eq_preset", self._eq_preset_name)
            self._settings.set("eq_preamp", self._eq_preamp)
            self._settings.set("eq_bands", list(self._eq_bands))
            self._apply_equalizer()
            self.equalizerChanged.emit()
        except Exception:
            pass

    @Slot()
    def resetEqualizer(self) -> None:
        self._eq_preset_name = "Flat"
        self._eq_preamp = 0.0
        self._eq_bands = [0.0] * 10
        self._settings.set("eq_preset", "Flat")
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

    # --- Video Color Adjustments (Brightness, Contrast, Saturation, Hue, Gamma) ---
    @Slot()
    def applyVideoAdjustments(self) -> None:
        self._apply_video_adjustments()

    @Slot()
    def resetVideoAdjustments(self) -> None:
        self._settings.set("video_brightness", 1.0)
        self._settings.set("video_contrast", 1.0)
        self._settings.set("video_saturation", 1.0)
        self._settings.set("video_hue", 0.0)
        self._settings.set("video_gamma", 1.0)
        self._apply_video_adjustments()

    def _apply_video_adjustments(self) -> None:
        if vlc is None or self._mp is None or not self._has_media:
            return
        try:
            b = float(self._settings.get("video_brightness") or 1.0)
            c = float(self._settings.get("video_contrast") or 1.0)
            s = float(self._settings.get("video_saturation") or 1.0)
            h = float(self._settings.get("video_hue") or 0.0)
            g = float(self._settings.get("video_gamma") or 1.0)
            enable = (
                abs(b - 1.0) > 0.01
                or abs(c - 1.0) > 0.01
                or abs(s - 1.0) > 0.01
                or abs(h) > 0.5
                or abs(g - 1.0) > 0.01
            )
            self._mp.video_set_adjust_int(vlc.VideoAdjustOption.Enable, 1 if enable else 0)
            if enable:
                self._mp.video_set_adjust_float(vlc.VideoAdjustOption.Brightness, b)
                self._mp.video_set_adjust_float(vlc.VideoAdjustOption.Contrast, c)
                self._mp.video_set_adjust_float(vlc.VideoAdjustOption.Saturation, s)
                self._mp.video_set_adjust_float(vlc.VideoAdjustOption.Hue, h)
                self._mp.video_set_adjust_float(vlc.VideoAdjustOption.Gamma, g)
        except Exception:
            pass

    # --- Snapshot & Clip Recording ---
    @Slot(result=str)
    def takeSnapshot(self) -> str:
        if not self._has_media:
            return ""
        img = self._frame_buffer.grab_image()
        if img is None or img.isNull():
            self.osdMessage.emit(self._tr("osd_no_frame", "No video frame available"))
            return ""
        folder = Path(str(self._settings.get("snapshot_folder") or (Path.home() / "Pictures" / "VLC Snapshots")))
        folder.mkdir(parents=True, exist_ok=True)
        fmt = str(self._settings.get("snapshot_format") or "png").lower()
        ext = "jpg" if fmt in ("jpg", "jpeg") else "png"
        ts = datetime.now().strftime("%Y%m%d-%H%M%S")
        out = folder / f"vlc-snap-{ts}.{ext}"
        img.save(str(out), "JPEG" if ext == "jpg" else "PNG", 92)
        self.osdMessage.emit(f"{self._tr('snapshot_saved', 'Snapshot saved')}: {out.name}")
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
        self._record_elapsed_sec = 0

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
            if not self._is_playing:
                QTimer.singleShot(150, lambda: self._rec_mp.set_pause(1) if self._rec_mp else None)
            self._is_recording = True
            self.recordingChanged.emit()
            self.osdMessage.emit(f"{self._tr('recording_started', 'Recording started')}: {out.name}")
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
        self._record_elapsed_sec = 0
        self.recordingChanged.emit()
        self.osdMessage.emit(f"{self._tr('recording_saved', 'Recording saved')}: {Path(self._record_output_path).name}")

    # --- Convert / Save (Transcode) ---
    @Slot(str, str, str)
    def startConvert(self, src_path: str, dst_path: str, profile: str) -> None:
        if self._inst is None or not src_path or not dst_path or self._is_converting:
            return
        profiles = {
            "mp4":  ("h264", "mp4a", "mp4",  True),
            "mkv":  ("h264", "mp4a", "mkv",  True),
            "webm": ("VP80", "vorb", "webm", True),
            "mp3":  ("",     "mp3",  "raw",  False),
            "flac": ("",     "flac", "raw",  False),
            "ogg":  ("",     "vorb", "ogg",  False),
        }
        vcodec, acodec, mux, has_vid = profiles.get(profile.lower(), profiles["mp4"])
        safe_dst = dst_path.replace("\\", "/")
        if has_vid:
            trans = f"vcodec={vcodec},vb=2500,acodec={acodec},ab=192,channels=2"
        else:
            trans = f"vcodec=none,acodec={acodec},ab=192,channels=2"
        sout = f":sout=#transcode{{{trans}}}:std{{access=file,mux={mux},dst='{safe_dst}'}}"

        try:
            m = self._inst.media_new(src_path)
            m.add_option(sout)
            m.add_option(":no-sout-display")
            self._conv_mp = self._inst.media_player_new()
            self._conv_mp.set_media(m)
            self._conv_mp.play()
            self._is_converting = True
            self._convert_progress = 0.0
            self._convert_status = f"Converting -> {Path(dst_path).name}"
            self.convertChanged.emit()
        except Exception as exc:
            self._convert_status = f"Convert error: {exc}"
            self.convertChanged.emit()

    @Slot()
    def cancelConvert(self) -> None:
        if self._conv_mp is not None:
            try:
                self._conv_mp.stop()
                self._conv_mp.release()
            except Exception:
                pass
            self._conv_mp = None
        self._is_converting = False
        self._convert_status = "Cancelled"
        self.convertChanged.emit()

    # --- HTTP Stream Output ---
    @Slot(int)
    def startHttpStream(self, port: int = 8080) -> None:
        if self._inst is None or not self._current_path:
            return
        self.stopHttpStream()
        port = max(1024, min(65535, int(port)))
        try:
            local_ip = socket.gethostbyname(socket.gethostname())
        except Exception:
            local_ip = "127.0.0.1"
        try:
            m = self._inst.media_new(self._current_path)
            m.add_option(f":sout=#transcode{{vcodec=h264,vb=2000,acodec=mp4a,ab=128}}:http{{mux=ts,dst=:{port}/stream}}")
            m.add_option(":sout-keep")
            self._stream_mp = self._inst.media_player_new()
            self._stream_mp.set_media(m)
            self._stream_mp.play()
            self._is_streaming = True
            self._stream_url = f"http://{local_ip}:{port}/stream"
            self.streamChanged.emit()
            self.osdMessage.emit(f"Streaming on {self._stream_url}")
        except Exception as exc:
            self.osdMessage.emit(f"Stream error: {exc}")

    @Slot()
    def stopHttpStream(self) -> None:
        if self._stream_mp is not None:
            try:
                self._stream_mp.stop()
                self._stream_mp.release()
            except Exception:
                pass
            self._stream_mp = None
        if self._is_streaming:
            self._is_streaming = False
            self._stream_url = ""
            self.streamChanged.emit()

    # --- Chromecast / Renderers ---
    @Slot()
    def refreshRenderers(self) -> None:
        if self._inst is None or vlc is None:
            return
        try:
            if self._rd is None:
                self._rd = self._inst.renderer_discoverer_new("microdns_renderer")
                if self._rd is None:
                    return
                em = self._rd.event_manager()

                def _on_added(event):
                    try:
                        item = vlc.libvlc_event_get_renderer_item(event) if hasattr(vlc, "libvlc_event_get_renderer_item") else None
                        if item:
                            with self._rd_lock:
                                self._rd_items.append(item)
                            self._renderersUpdated.emit()
                    except Exception:
                        pass

                em.event_attach(vlc.EventType.RendererDiscovererItemAdded, _on_added)
                self._rd.start()
            self.renderersChanged.emit()
        except Exception:
            pass

    @Slot(int)
    def castToRenderer(self, index: int) -> None:
        if self._mp is None:
            return
        with self._rd_lock:
            if 0 <= index < len(self._rd_items):
                item = self._rd_items[index]
                try:
                    self._mp.set_renderer(item)
                    self._active_renderer_name = item.name() or f"Renderer {index + 1}"
                    self.renderersChanged.emit()
                    self.osdMessage.emit(f"Casting to {self._active_renderer_name}")
                except Exception as exc:
                    self.osdMessage.emit(f"Cast error: {exc}")

    @Slot()
    def stopCasting(self) -> None:
        if self._mp is not None:
            try:
                self._mp.set_renderer(None)
            except Exception:
                pass
        self._active_renderer_name = ""
        self.renderersChanged.emit()
        self.osdMessage.emit("Stopped casting")

    # --- Media Information (General Metadata + Codec Tracks + Live Stats) ---
    @Slot(result="QVariantMap")
    def getMediaInfo(self) -> dict[str, Any]:
        info: dict[str, Any] = {
            "general": {
                "title": self._current_title,
                "artist": self._current_artist,
                "album": self._current_album,
                "date": "",
                "genre": "",
                "description": "",
                "url": self._current_path,
                "cover_url": self._current_cover_url,
            },
            "codecs": [],
            "stats": {
                "read_bytes": 0,
                "input_bitrate": 0.0,
                "demux_bitrate": 0.0,
                "decoded_video": 0,
                "displayed_pictures": 0,
                "lost_pictures": 0,
                "decoded_audio": 0,
                "played_abuffers": 0,
                "lost_abuffers": 0,
            },
        }
        if self._mp is None or vlc is None or not self._has_media:
            return info
        m = self._mp.get_media()
        if m is None:
            return info
        try:
            def _meta(mt) -> str:
                return m.get_meta(mt) or ""
            info["general"] = {
                "title": _meta(vlc.Meta.Title) or self._current_title,
                "artist": _meta(vlc.Meta.Artist) or self._current_artist,
                "album": _meta(vlc.Meta.Album) or self._current_album,
                "date": _meta(vlc.Meta.Date),
                "genre": _meta(vlc.Meta.Genre),
                "description": _meta(vlc.Meta.Description),
                "url": self._current_path,
                "cover_url": _meta(vlc.Meta.ArtworkURL) or self._current_cover_url,
            }
        except Exception:
            pass

        try:
            codecs = []
            for i, tr in enumerate(m.tracks_get() or []):
                entry: dict[str, Any] = {
                    "stream": i,
                    "type": str(tr.type).split(".")[-1].capitalize(),
                    "codec": _fourcc_to_str(tr.original_fourcc or tr.codec),
                    "bitrate": 0,
                    "language": "",
                    "details": "",
                }
                if tr.type == vlc.TrackType.video and tr.audio:
                    v = ctypes.cast(tr.audio, ctypes.POINTER(vlc.VideoTrack)).contents
                    fps = (v.frame_rate_num / v.frame_rate_den) if v.frame_rate_den else 0.0
                    res_w = int(v.width) or self._frame_buffer.resolution[0]
                    res_h = int(v.height) or self._frame_buffer.resolution[1]
                    entry["details"] = f"{res_w}×{res_h}" + (f" @ {fps:.2f} fps" if fps > 0 else "")
                elif tr.type == vlc.TrackType.audio and tr.audio:
                    a = tr.audio.contents
                    entry["details"] = f"{int(a.rate)} Hz, {int(a.channels)} ch"
                elif tr.type == vlc.TrackType.text and tr.audio:
                    sub = ctypes.cast(tr.audio, ctypes.POINTER(vlc.SubtitleTrack)).contents
                    enc = sub.encoding.decode("utf-8", errors="ignore") if sub.encoding else ""
                    entry["details"] = enc or "Subtitle"
                codecs.append(entry)
            info["codecs"] = codecs
        except Exception:
            pass

        try:
            st = vlc.MediaStats()
            if m.get_stats(st):
                info["stats"] = {
                    "read_bytes": int(st.read_bytes),
                    "input_bitrate": round(float(st.input_bitrate) * 8000.0, 1),
                    "demux_bitrate": round(float(st.demux_bitrate) * 8000.0, 1),
                    "decoded_video": int(st.decoded_video),
                    "displayed_pictures": int(st.displayed_pictures),
                    "lost_pictures": int(st.lost_pictures),
                    "decoded_audio": int(st.decoded_audio),
                    "played_abuffers": int(st.played_abuffers),
                    "lost_abuffers": int(st.lost_abuffers),
                }
        except Exception:
            pass
        return info

    @Slot(str, str, str, str, str, str, result=bool)
    def saveMediaMeta(self, title: str, artist: str, album: str, date: str, genre: str, desc: str) -> bool:
        if self._mp is None or vlc is None or not self._has_media:
            return False
        m = self._mp.get_media()
        if m is None:
            return False
        try:
            m.set_meta(vlc.Meta.Title, title)
            m.set_meta(vlc.Meta.Artist, artist)
            m.set_meta(vlc.Meta.Album, album)
            m.set_meta(vlc.Meta.Date, date)
            m.set_meta(vlc.Meta.Genre, genre)
            m.set_meta(vlc.Meta.Description, desc)
            ok = bool(m.save_meta())
            if ok:
                self._current_title = title or self._current_title
                self._current_artist = artist
                self._current_album = album
                self.mediaChanged.emit()
            return ok
        except Exception:
            return False

    # --- Logs management ---
    @Slot()
    def clearLogs(self) -> None:
        with self._logs_lock:
            self._logs.clear()
            self._logs_dirty = False
        self.logsChanged.emit()

    @Slot(str, result=bool)
    def saveLogs(self, file_path: str) -> bool:
        if not file_path:
            return False
        try:
            with self._logs_lock:
                snap = list(self._logs)
            lines = [f"[{e['time']}] [{e['level']}] ({e['module']}) {e['message']}" for e in snap]
            Path(file_path).write_text("\n".join(lines), encoding="utf-8")
            return True
        except Exception:
            return False

    # --- Internal Polling Timers ---
    def _poll_state(self) -> None:
        if self._logs_dirty:
            with self._logs_lock:
                self._logs_dirty = False
            self.logsChanged.emit()
        # Poll Convert / Save progress if active
        if self._is_converting and self._conv_mp is not None:
            try:
                cst = self._conv_mp.get_state()
                pos = self._conv_mp.get_position()
                if pos >= 0:
                    self._convert_progress = max(0.0, min(1.0, float(pos)))
                if cst in (vlc.State.Ended, vlc.State.Error):
                    self._convert_progress = 1.0 if cst == vlc.State.Ended else self._convert_progress
                    self._convert_status = "Completed" if cst == vlc.State.Ended else "Conversion failed"
                    self._is_converting = False
                    self._conv_mp.release()
                    self._conv_mp = None
                self.convertChanged.emit()
            except Exception:
                pass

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
                self.osdMessage.emit(self._tr("osd_sleep_stopped", "Sleep Timer: Playback stopped"))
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

    def _tick_second(self) -> None:
        if self._is_recording and self._is_playing:
            self._record_elapsed_sec += 1
            self.recordingChanged.emit()

        if self._sleep_mode != "minutes" or self._sleep_remaining_sec <= 0:
            return
        self._sleep_remaining_sec -= 1
        self.sleepTimerChanged.emit()
        if self._sleep_remaining_sec <= 0:
            self._sleep_mode = "off"
            self.sleepTimerChanged.emit()
            self.pause()
            self.osdMessage.emit(self._tr("osd_sleep_expired", "Sleep Timer expired"))

    def _persist_resume_position(self) -> None:
        if self._has_media and self._current_path and self._settings.get("remember_position") and self._position_ms > 2000:
            self._library.updateResumePosition(self._current_path, self._position_ms, self._duration_ms)

    def shutdown(self) -> None:
        self._shutting_down = True
        self._frame_buffer.set_shutting_down(True)
        self._persist_resume_position()
        if self._is_recording:
            self.stopRecording()
        if self._is_converting:
            self.cancelConvert()
        if self._is_streaming:
            self.stopHttpStream()
        self._poll_timer.stop()
        self._sleep_timer.stop()
        self._resume_timer.stop()
        self._rebuild_timer.stop()
        if self._audio_bridge is not None:
            self._audio_bridge.shutdown()
        if self._rd is not None:
            try:
                self._rd.stop()
                self._rd.release()
            except Exception:
                pass
            self._rd = None
        mp = self._mp
        inst = self._inst
        self._mp = None
        self._inst = None
        if mp is not None or inst is not None:
            def _stop_worker() -> None:
                try:
                    if mp is not None:
                        mp.stop()
                        mp.release()
                except Exception:
                    pass
                try:
                    if inst is not None:
                        inst.log_unset()
                        inst.release()
                except Exception:
                    pass
            t = threading.Thread(target=_stop_worker, daemon=True)
            t.start()
            t.join(timeout=0.9)

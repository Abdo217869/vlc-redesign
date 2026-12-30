from __future__ import annotations

import ctypes
import hashlib
import os
import queue
import threading
import time
from pathlib import Path
from typing import Optional

from PySide6.QtCore import QObject, QSize, Qt, Signal, Slot
from PySide6.QtGui import QColor, QFont, QImage, QPainter
from PySide6.QtQuick import QQuickImageProvider

from core.library_manager import format_duration_ms


class SeekPreviewProvider(QQuickImageProvider):
    """Provides seekbar hover frame previews and media thumbnails to QML via image://preview/..."""

    def __init__(self, cache_dir: Path) -> None:
        super().__init__(QQuickImageProvider.Image)
        self._cache_dir = cache_dir
        self._cache_dir.mkdir(parents=True, exist_ok=True)
        self._lock = threading.Lock()
        self._latest_preview: Optional[QImage] = None
        self._latest_time_ms: int = -1

    def set_preview_image(self, img: QImage, time_ms: int) -> None:
        with self._lock:
            self._latest_preview = img.copy()
            self._latest_time_ms = time_ms

    def clear_preview(self) -> None:
        with self._lock:
            self._latest_preview = None
            self._latest_time_ms = -1

    def requestImage(self, id_str: str, size: QSize, requestedSize: QSize) -> QImage:
        with self._lock:
            if self._latest_preview is not None and not self._latest_preview.isNull():
                return self._latest_preview.copy()

        w, h = 224, 126
        img = QImage(w, h, QImage.Format_RGB32)
        img.fill(QColor("#141414"))
        p = QPainter(img)
        p.setPen(QColor("#888888"))
        p.setFont(QFont("Inter", 11))
        label = ""
        if "t=" in id_str:
            try:
                ms = int(id_str.split("t=")[1].split("&")[0])
                label = format_duration_ms(ms)
            except Exception:
                pass
        p.drawText(img.rect(), 0x0084, label or "Preview")
        p.end()
        return img


class FramePreviewExtractor(QObject):
    """Lightweight background libVLC frame extractor for seekbar hover previews & queued library thumbnails."""

    previewReady = Signal(int)
    thumbnailSaved = Signal(str, str)

    def __init__(self, vlc_module, provider: SeekPreviewProvider, thumbs_dir: Path, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._vlc = vlc_module
        self._provider = provider
        self._thumbs_dir = thumbs_dir
        self._thumbs_dir.mkdir(parents=True, exist_ok=True)
        self._lock = threading.Lock()
        self._current_path = ""
        self._pending_ms = -1
        self._worker_running = False
        self._last_extracted_ms = -99999
        self._inst = None
        self._mp = None
        self._w = 224
        self._h = 126
        self._buf = (ctypes.c_ubyte * (self._w * self._h * 4))()
        self._frame_event = threading.Event()
        self._cb_refs = []

        # Background single-item-at-a-time library thumbnail queue
        self._thumb_queue: queue.Queue[tuple[str, int]] = queue.Queue()
        self._thumb_queued_paths: set[str] = set()
        self._thumb_thread_started = False

    def _ensure_player(self) -> bool:
        if self._vlc is None:
            return False
        if self._mp is not None:
            return True
        try:
            self._inst = self._vlc.Instance(
                "--no-audio",
                "--no-sub-autodetect-file",
                "--no-spu",
                "--no-osd",
                "--quiet",
            )
            self._mp = self._inst.media_player_new()
            buf_ptr = ctypes.addressof(self._buf)
            frame_ev = self._frame_event

            @self._vlc.CallbackDecorators.VideoLockCb
            def _lock_cb(opaque, planes):
                planes[0] = buf_ptr
                return None

            @self._vlc.CallbackDecorators.VideoDisplayCb
            def _display_cb(opaque, picture):
                frame_ev.set()

            self._cb_refs = [_lock_cb, _display_cb]
            self._mp.video_set_format("RV32", self._w, self._h, self._w * 4)
            self._mp.video_set_callbacks(_lock_cb, None, _display_cb, None)
            return True
        except Exception:
            return False

    def set_media(self, path: str) -> None:
        with self._lock:
            self._current_path = path
            self._last_extracted_ms = -99999
        self._provider.clear_preview()

    @Slot(int)
    def requestPreview(self, time_ms: int) -> None:
        if not self._current_path or self._current_path.startswith(("http://", "https://", "rtsp://")):
            return
        bucket_ms = (max(0, int(time_ms)) // 1000) * 1000
        with self._lock:
            if abs(bucket_ms - self._last_extracted_ms) < 800:
                return
            self._pending_ms = bucket_ms
            if self._worker_running:
                return
            self._worker_running = True
        threading.Thread(target=self._run_loop, daemon=True).start()

    def _run_loop(self) -> None:
        try:
            if not self._ensure_player():
                return
            loaded_path = ""
            while True:
                with self._lock:
                    target_ms = self._pending_ms
                    media_path = self._current_path
                    self._pending_ms = -1
                if target_ms < 0 or not media_path or not os.path.isfile(media_path):
                    break

                if loaded_path != media_path:
                    media = self._inst.media_new(media_path)
                    self._mp.set_media(media)
                    self._frame_event.clear()
                    self._mp.play()
                    self._frame_event.wait(timeout=1.0)
                    loaded_path = media_path

                self._frame_event.clear()
                self._mp.set_time(target_ms)
                if self._mp.get_state() != self._vlc.State.Playing:
                    self._mp.play()
                if self._frame_event.wait(timeout=0.75):
                    mv = memoryview(self._buf)
                    img = QImage(mv, self._w, self._h, self._w * 4, QImage.Format_RGB32).copy()
                    self._provider.set_preview_image(img, target_ms)
                    with self._lock:
                        self._last_extracted_ms = target_ms
                    self.previewReady.emit(target_ms)
                self._mp.set_pause(1)
                time.sleep(0.05)
        except Exception:
            pass
        finally:
            try:
                if self._mp is not None:
                    self._mp.stop()
            except Exception:
                pass
            with self._lock:
                self._worker_running = False

    def queue_library_thumbnail(self, path: str, duration_ms: int = 0) -> None:
        if not path or not os.path.isfile(path) or self._vlc is None:
            return
        norm = os.path.normpath(path)
        h = hashlib.md5(norm.encode("utf-8", errors="ignore")).hexdigest()
        out = self._thumbs_dir / f"vid_{h}.jpg"
        if out.exists():
            self.thumbnailSaved.emit(norm, str(out))
            return
        with self._lock:
            if norm in self._thumb_queued_paths:
                return
            self._thumb_queued_paths.add(norm)
            if not self._thumb_thread_started:
                self._thumb_thread_started = True
                threading.Thread(target=self._thumb_worker_loop, daemon=True).start()
        target_ms = max(1500, int(duration_ms * 0.10)) if duration_ms > 0 else 2500
        self._thumb_queue.put((norm, target_ms))

    def _thumb_worker_loop(self) -> None:
        """Dedicated sequential worker generating one library video thumbnail at a time."""
        w, h = 320, 180
        buf = (ctypes.c_ubyte * (w * h * 4))()
        ev = threading.Event()
        inst = None
        mp = None
        try:
            inst = self._vlc.Instance("--no-audio", "--no-sub-autodetect-file", "--no-spu", "--no-osd", "--quiet")
            mp = inst.media_player_new()
            buf_ptr = ctypes.addressof(buf)

            @self._vlc.CallbackDecorators.VideoLockCb
            def _t_lock(opaque, planes):
                planes[0] = buf_ptr
                return None

            @self._vlc.CallbackDecorators.VideoDisplayCb
            def _t_disp(opaque, picture):
                ev.set()

            mp.video_set_format("RV32", w, h, w * 4)
            mp.video_set_callbacks(_t_lock, None, _t_disp, None)

            while True:
                path, target_ms = self._thumb_queue.get()
                try:
                    if not os.path.isfile(path):
                        continue
                    h_id = hashlib.md5(path.encode("utf-8", errors="ignore")).hexdigest()
                    out = self._thumbs_dir / f"vid_{h_id}.jpg"
                    if out.exists():
                        self.thumbnailSaved.emit(path, str(out))
                        continue
                    media = inst.media_new(path)
                    mp.set_media(media)
                    ev.clear()
                    mp.play()
                    if ev.wait(timeout=1.5):
                        mp.set_time(target_ms)
                        ev.clear()
                        ev.wait(timeout=1.0)
                        mv = memoryview(buf)
                        img = QImage(mv, w, h, w * 4, QImage.Format_RGB32).copy()
                        if not img.isNull():
                            img.save(str(out), "JPEG", 82)
                            self.thumbnailSaved.emit(path, str(out))
                    mp.stop()
                except Exception:
                    pass
                time.sleep(0.08)
        except Exception:
            pass

    def capture_library_thumb(self, path: str, img: QImage) -> str:
        if not path or img.isNull():
            return ""
        h = hashlib.md5(os.path.normpath(path).encode("utf-8", errors="ignore")).hexdigest()
        out = self._thumbs_dir / f"vid_{h}.jpg"
        scaled = img.scaled(480, 270, Qt.KeepAspectRatio, Qt.SmoothTransformation)
        scaled.save(str(out), "JPEG", 82)
        self.thumbnailSaved.emit(path, str(out))
        return str(out)

from __future__ import annotations

import ctypes
import threading
from typing import Optional

from PySide6.QtCore import QObject, Property, QRectF, Qt, Signal, Slot
from PySide6.QtGui import QImage
from PySide6.QtQuick import QQuickItem, QSGSimpleTextureNode, QSGTexture


class VideoFrameBuffer(QObject):
    """Thread-safe double-buffered RV32 frame store fed by libVLC callbacks (single-copy)."""

    frameReady = Signal()
    resolutionChanged = Signal(int, int)

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._lock = threading.Lock()
        self._width = 0
        self._height = 0
        self._buf_a: Optional[ctypes.Array] = None
        self._buf_b: Optional[ctypes.Array] = None
        self._front_is_a = True
        self._has_frame = False
        self._dirty = False
        self._frame_seq = 0
        self._shutting_down = False

    def set_shutting_down(self, flag: bool) -> None:
        self._shutting_down = bool(flag)

    def configure(self, width: int, height: int) -> None:
        width = max(2, int(width))
        height = max(2, int(height))
        byte_len = width * height * 4
        with self._lock:
            self._width = width
            self._height = height
            self._buf_a = (ctypes.c_ubyte * byte_len)()
            self._buf_b = (ctypes.c_ubyte * byte_len)()
            self._front_is_a = True
            self._has_frame = False
            self._dirty = False
        self.resolutionChanged.emit(width, height)

    def back_buffer_ptr(self) -> int:
        with self._lock:
            buf = self._buf_b if self._front_is_a else self._buf_a
            if buf is None:
                return 0
            return ctypes.addressof(buf)

    def swap_and_notify(self) -> None:
        if self._shutting_down:
            return
        with self._lock:
            self._front_is_a = not self._front_is_a
            self._has_frame = True
            self._dirty = True
            self._frame_seq += 1
        self.frameReady.emit()

    def clear(self) -> None:
        with self._lock:
            self._has_frame = False
            self._dirty = True
            self._frame_seq += 1
        self.frameReady.emit()

    @property
    def frame_seq(self) -> int:
        return self._frame_seq

    def grab_image(self) -> Optional[QImage]:
        """Single-copy QImage creation directly from the front ctypes buffer under lock."""
        with self._lock:
            if not self._has_frame or self._width <= 0 or self._height <= 0:
                return None
            buf = self._buf_a if self._front_is_a else self._buf_b
            if buf is None:
                return None
            # Wrap ctypes buffer via zero-copy memoryview, then perform ONE QImage.copy()
            mv = memoryview(buf)
            img = QImage(mv, self._width, self._height, self._width * 4, QImage.Format_RGB32)
            out = img.copy()
            self._dirty = False
            return out

    @property
    def resolution(self) -> tuple[int, int]:
        with self._lock:
            return (self._width, self._height)


class VlcVideoSurface(QQuickItem):
    """GPU-composited Qt Quick Scene Graph video surface (zero HWND z-order conflicts)."""

    aspectRatioChanged = Signal()
    hasFrameChanged = Signal()

    _shared_buffer: Optional[VideoFrameBuffer] = None

    @classmethod
    def set_shared_buffer(cls, buf: VideoFrameBuffer) -> None:
        cls._shared_buffer = buf

    def __init__(self, parent: QQuickItem | None = None) -> None:
        super().__init__(parent)
        self.setFlag(QQuickItem.ItemHasContents, True)
        self._aspect_mode = "Default"
        self._has_frame = False
        self._last_uploaded_seq = -1
        self._last_img_size = (0, 0)
        if VlcVideoSurface._shared_buffer is not None:
            VlcVideoSurface._shared_buffer.frameReady.connect(
                self._on_frame_ready, Qt.QueuedConnection
            )

    @Slot()
    def _on_frame_ready(self) -> None:
        buf = VlcVideoSurface._shared_buffer
        has_now = bool(buf and buf._has_frame)
        if has_now != self._has_frame:
            self._has_frame = has_now
            self.hasFrameChanged.emit()
        if self.isVisible():
            self.update()

    @Property(str, notify=aspectRatioChanged)
    def aspectRatio(self) -> str:
        return self._aspect_mode

    @aspectRatio.setter
    def aspectRatio(self, mode: str) -> None:
        if mode != self._aspect_mode:
            self._aspect_mode = mode
            self.aspectRatioChanged.emit()
            self.update()

    @Property(bool, notify=hasFrameChanged)
    def hasFrame(self) -> bool:
        return self._has_frame

    def _compute_target_rect(self, img_w: int, img_h: int) -> QRectF:
        item_w = max(1.0, self.width())
        item_h = max(1.0, self.height())
        if self._aspect_mode == "Fill":
            return QRectF(0.0, 0.0, item_w, item_h)

        ratio_map = {
            "16:9": 16.0 / 9.0,
            "4:3": 4.0 / 3.0,
            "21:9": 21.0 / 9.0,
            "16:10": 16.0 / 10.0,
            "1:1": 1.0,
        }
        target_ratio = ratio_map.get(self._aspect_mode, img_w / max(1.0, float(img_h)))
        item_ratio = item_w / item_h

        if item_ratio > target_ratio:
            draw_h = item_h
            draw_w = draw_h * target_ratio
        else:
            draw_w = item_w
            draw_h = draw_w / target_ratio

        x = (item_w - draw_w) * 0.5
        y = (item_h - draw_h) * 0.5
        return QRectF(x, y, draw_w, draw_h)

    def updatePaintNode(self, oldNode, updatePaintNodeData):
        buf = VlcVideoSurface._shared_buffer
        win = self.window()
        if buf is None or win is None:
            return None

        if not buf._has_frame:
            self._last_uploaded_seq = -1
            return None

        node = oldNode if isinstance(oldNode, QSGSimpleTextureNode) else QSGSimpleTextureNode()
        seq = buf.frame_seq

        # Skip texture upload if no new frame arrived since last paint (only update geometry rect)
        if seq == self._last_uploaded_seq and isinstance(oldNode, QSGSimpleTextureNode) and self._last_img_size[0] > 0:
            node.setRect(self._compute_target_rect(self._last_img_size[0], self._last_img_size[1]))
            return node

        img = buf.grab_image()
        if img is None or img.isNull():
            return oldNode

        node.setOwnsTexture(True)
        tex = win.createTextureFromImage(img)
        if tex is None:
            return oldNode
        node.setTexture(tex)
        node.setFiltering(QSGTexture.Filtering.Linear)
        self._last_uploaded_seq = seq
        self._last_img_size = (img.width(), img.height())
        node.setRect(self._compute_target_rect(img.width(), img.height()))
        return node

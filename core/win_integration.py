from __future__ import annotations

import ctypes
import os
from ctypes import wintypes
from typing import Optional

from PySide6.QtCore import QAbstractNativeEventFilter, QObject, Signal


# Windows Taskbar Progress States (TBPFLAG)
TBPF_NOPROGRESS = 0x0
TBPF_INDETERMINATE = 0x1
TBPF_NORMAL = 0x2
TBPF_ERROR = 0x4
TBPF_PAUSED = 0x8

WM_APPCOMMAND = 0x0319
APPCOMMAND_MEDIA_NEXTTRACK = 11
APPCOMMAND_MEDIA_PREVIOUSTRACK = 12
APPCOMMAND_MEDIA_STOP = 13
APPCOMMAND_MEDIA_PLAY_PAUSE = 14
APPCOMMAND_MEDIA_PLAY = 46
APPCOMMAND_MEDIA_PAUSE = 47


class GUID(ctypes.Structure):
    _fields_ = [
        ("Data1", wintypes.DWORD),
        ("Data2", wintypes.WORD),
        ("Data3", wintypes.WORD),
        ("Data4", ctypes.c_ubyte * 8),
    ]

    @classmethod
    def from_string(cls, s: str) -> "GUID":
        import uuid
        u = uuid.UUID(s)
        data4 = (ctypes.c_ubyte * 8)(*u.bytes[8:])
        return cls(u.time_low, u.time_mid, u.time_hi_version, data4)


CLSID_TaskbarList = GUID.from_string("{56FDF344-FD6D-11D0-958A-006097C9A090}")
IID_ITaskbarList3 = GUID.from_string("{EA1AFB91-9E28-4B86-90E9-9E9F8A5EEFAF}")


class WindowsTaskbarProgress:
    """Lightweight ctypes COM wrapper for Windows ITaskbarList3 progress indicator.
    Skips gracefully on non-Windows or if COM initialization fails."""

    def __init__(self, hwnd: int) -> None:
        self._hwnd = int(hwnd or 0)
        self._ptr = ctypes.c_void_p()
        self._set_progress_value = None
        self._set_progress_state = None
        if os.name != "nt" or not self._hwnd:
            return
        try:
            ole32 = ctypes.windll.ole32
            ole32.CoInitialize(None)
            hr = ole32.CoCreateInstance(
                ctypes.byref(CLSID_TaskbarList),
                None,
                1,  # CLSCTX_INPROC_SERVER
                ctypes.byref(IID_ITaskbarList3),
                ctypes.byref(self._ptr),
            )
            if hr != 0 or not self._ptr.value:
                return
            # Read vtable of ITaskbarList3:
            # 0: QueryInterface, 1: AddRef, 2: Release, 3: HrInit
            # 9: SetProgressValue(this, hwnd, ullCompleted, ullTotal)
            # 10: SetProgressState(this, hwnd, tbpFlags)
            vtable = ctypes.cast(self._ptr, ctypes.POINTER(ctypes.POINTER(ctypes.c_void_p))).contents
            hr_init_fn = ctypes.WINFUNCTYPE(ctypes.c_long, ctypes.c_void_p)(vtable[3])
            hr_init_fn(self._ptr)
            self._set_progress_value = ctypes.WINFUNCTYPE(
                ctypes.c_long, ctypes.c_void_p, wintypes.HWND, ctypes.c_uint64, ctypes.c_uint64
            )(vtable[9])
            self._set_progress_state = ctypes.WINFUNCTYPE(
                ctypes.c_long, ctypes.c_void_p, wintypes.HWND, ctypes.c_int
            )(vtable[10])
        except Exception:
            self._ptr = ctypes.c_void_p()
            self._set_progress_value = None
            self._set_progress_state = None

    def update(self, pos_ms: int, dur_ms: int, is_playing: bool, has_media: bool) -> None:
        if self._set_progress_state is None or self._set_progress_value is None or not self._hwnd:
            return
        try:
            if not has_media or dur_ms <= 0:
                self._set_progress_state(self._ptr, self._hwnd, TBPF_NOPROGRESS)
                return
            state = TBPF_NORMAL if is_playing else TBPF_PAUSED
            self._set_progress_state(self._ptr, self._hwnd, state)
            self._set_progress_value(self._ptr, self._hwnd, max(0, int(pos_ms)), max(1, int(dur_ms)))
        except Exception:
            pass


class WindowsMediaKeyFilter(QAbstractNativeEventFilter):
    """Captures Windows WM_APPCOMMAND hardware media keys cleanly."""

    def __init__(self, emitter: "WindowsIntegration") -> None:
        super().__init__()
        self._emitter = emitter

    def nativeEventFilter(self, eventType, message):
        if os.name != "nt":
            return False, 0
        try:
            msg = wintypes.MSG.from_address(int(message))
            if msg.message == WM_APPCOMMAND:
                cmd = (msg.lParam >> 16) & 0x0FFF
                if cmd in (APPCOMMAND_MEDIA_PLAY_PAUSE, APPCOMMAND_MEDIA_PLAY, APPCOMMAND_MEDIA_PAUSE):
                    self._emitter.mediaKeyPressed.emit("play_pause")
                    return True, 1
                if cmd == APPCOMMAND_MEDIA_STOP:
                    self._emitter.mediaKeyPressed.emit("stop")
                    return True, 1
                if cmd == APPCOMMAND_MEDIA_NEXTTRACK:
                    self._emitter.mediaKeyPressed.emit("next")
                    return True, 1
                if cmd == APPCOMMAND_MEDIA_PREVIOUSTRACK:
                    self._emitter.mediaKeyPressed.emit("prev")
                    return True, 1
        except Exception:
            pass
        return False, 0


class WindowsIntegration(QObject):
    mediaKeyPressed = Signal(str)

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._taskbar: Optional[WindowsTaskbarProgress] = None
        self._event_filter = WindowsMediaKeyFilter(self)

    @property
    def event_filter(self) -> WindowsMediaKeyFilter:
        return self._event_filter

    def attach_window(self, hwnd: int) -> None:
        if os.name == "nt" and hwnd:
            self._taskbar = WindowsTaskbarProgress(hwnd)

    def update_taskbar_progress(self, pos_ms: int, dur_ms: int, is_playing: bool, has_media: bool) -> None:
        if self._taskbar is not None:
            self._taskbar.update(pos_ms, dur_ms, is_playing, has_media)

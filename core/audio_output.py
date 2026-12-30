from __future__ import annotations

import array
import math
import threading
import time
from typing import Any, Optional

from PySide6.QtCore import QIODevice, QObject, QTimer, Signal, Slot
from PySide6.QtMultimedia import QAudioDevice, QAudioFormat, QAudioSink, QMediaDevices


SAMPLE_RATE = 48000
CHANNELS = 2
BYTES_PER_SAMPLE = 2
FRAME_BYTES = CHANNELS * BYTES_PER_SAMPLE
# Cap ring buffer to ~180 ms to guarantee tight A/V sync without drift
MAX_BUFFER_BYTES = int(SAMPLE_RATE * FRAME_BYTES * 0.18)


class PcmRingDevice(QIODevice):
    """Thread-safe pull-mode QIODevice streaming libVLC S16N PCM into QtMultimedia QAudioSink
    while computing real stereo RMS audio levels."""

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._lock = threading.Lock()
        self._buf = bytearray()
        self._paused = False
        self._muted = False
        self._volume = 85  # 0..200
        self._channel_mode = "stereo"  # stereo | mono | left | right | reverse
        self._level_l = 0.0
        self._level_r = 0.0
        self._last_pcm_ts = 0.0
        self.open(QIODevice.OpenModeFlag.ReadOnly)

    def set_volume(self, vol: int) -> None:
        with self._lock:
            self._volume = max(0, min(200, int(vol)))

    def set_muted(self, muted: bool) -> None:
        with self._lock:
            self._muted = bool(muted)
            if self._muted:
                self._level_l = 0.0
                self._level_r = 0.0

    def set_channel_mode(self, mode: str) -> None:
        with self._lock:
            self._channel_mode = mode or "stereo"

    def set_paused(self, paused: bool) -> None:
        with self._lock:
            self._paused = bool(paused)
            if self._paused:
                self._level_l = 0.0
                self._level_r = 0.0

    def flush(self) -> None:
        with self._lock:
            self._buf.clear()
            self._level_l = 0.0
            self._level_r = 0.0

    def get_levels(self) -> tuple[float, float]:
        with self._lock:
            # Smoothly decay if no PCM received recently (>120ms)
            if time.monotonic() - self._last_pcm_ts > 0.12 or self._paused or self._muted:
                self._level_l *= 0.65
                self._level_r *= 0.65
                if self._level_l < 0.005:
                    self._level_l = 0.0
                if self._level_r < 0.005:
                    self._level_r = 0.0
            return (self._level_l, self._level_r)

    def push_pcm(self, raw_bytes: bytes) -> None:
        if not raw_bytes:
            return
        samples = array.array("h")
        samples.frombytes(raw_bytes)
        n = len(samples)
        if n < 2:
            return

        with self._lock:
            vol = 0.0 if self._muted else (self._volume / 100.0)
            mode = self._channel_mode

        # Channel routing & software volume scaling
        if mode != "stereo" or abs(vol - 1.0) > 0.005:
            if vol <= 0.0001:
                for i in range(n):
                    samples[i] = 0
            else:
                for i in range(0, n - 1, 2):
                    l_s = samples[i]
                    r_s = samples[i + 1]
                    if mode == "mono":
                        m = (l_s + r_s) >> 1
                        l_s = m
                        r_s = m
                    elif mode == "left":
                        r_s = l_s
                    elif mode == "right":
                        l_s = r_s
                    elif mode == "reverse":
                        l_s, r_s = r_s, l_s

                    if abs(vol - 1.0) > 0.005:
                        lv = int(l_s * vol)
                        rv = int(r_s * vol)
                        samples[i] = 32767 if lv > 32767 else (-32768 if lv < -32768 else lv)
                        samples[i + 1] = 32767 if rv > 32767 else (-32768 if rv < -32768 else rv)
                    else:
                        samples[i] = l_s
                        samples[i + 1] = r_s

        # Real stereo RMS computation (subsampled stride for low CPU)
        stride = 8 if n > 512 else 2
        sum_l = 0.0
        sum_r = 0.0
        cnt = 0
        for i in range(0, n - 1, stride):
            lv = samples[i]
            rv = samples[i + 1]
            sum_l += lv * lv
            sum_r += rv * rv
            cnt += 1

        if cnt > 0:
            rms_l = math.sqrt(sum_l / cnt) / 32768.0
            rms_r = math.sqrt(sum_r / cnt) / 32768.0
            # Perceptual dB scale: -52 dB -> 0.0, 0 dB -> 1.0
            db_l = 20.0 * math.log10(max(rms_l, 1e-6))
            db_r = 20.0 * math.log10(max(rms_r, 1e-6))
            norm_l = max(0.0, min(1.0, (db_l + 52.0) / 52.0))
            norm_r = max(0.0, min(1.0, (db_r + 52.0) / 52.0))
        else:
            norm_l = 0.0
            norm_r = 0.0

        out_bytes = samples.tobytes()
        with self._lock:
            self._level_l = max(norm_l, self._level_l * 0.72)
            self._level_r = max(norm_r, self._level_r * 0.72)
            self._last_pcm_ts = time.monotonic()
            self._buf.extend(out_bytes)
            overflow = len(self._buf) - MAX_BUFFER_BYTES
            if overflow > 0:
                # Keep frame-aligned
                overflow -= overflow % FRAME_BYTES
                if overflow > 0:
                    del self._buf[:overflow]

    def bytesAvailable(self) -> int:
        with self._lock:
            return max(len(self._buf), 1920) + super().bytesAvailable()

    def isSequential(self) -> bool:
        return True

    def readData(self, maxlen: int) -> bytes:
        if maxlen <= 0:
            return b""
        # Keep frame alignment (4 bytes per stereo S16 frame)
        maxlen -= maxlen % FRAME_BYTES
        if maxlen <= 0:
            return b""
        with self._lock:
            if self._paused or not self._buf:
                # Return short silence chunk so sink stays alive cleanly
                return b"\x00" * min(maxlen, 1920)
            take = min(maxlen, len(self._buf))
            take -= take % FRAME_BYTES
            if take <= 0:
                return b"\x00" * min(maxlen, 1920)
            chunk = bytes(self._buf[:take])
            del self._buf[:take]
            return chunk


class QtAudioBridge(QObject):
    """Bridges libVLC amem S16N PCM callbacks to QtMultimedia QAudioSink with real stereo metering
    and output device switching."""

    levelsUpdated = Signal(float, float)

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._ring = PcmRingDevice(self)
        self._sink: Optional[QAudioSink] = None
        self._device_id: str = ""
        self._started = False
        self._init_sink()

        # Throttled 20 Hz UI level notification timer
        self._meter_timer = QTimer(self)
        self._meter_timer.setInterval(50)
        self._meter_timer.timeout.connect(self._emit_levels)
        self._meter_timer.start()

    def _build_format(self) -> QAudioFormat:
        fmt = QAudioFormat()
        fmt.setSampleRate(SAMPLE_RATE)
        fmt.setChannelCount(CHANNELS)
        fmt.setSampleFormat(QAudioFormat.SampleFormat.Int16)
        return fmt

    def _resolve_device(self, device_id: str) -> QAudioDevice:
        if device_id:
            for dev in QMediaDevices.audioOutputs():
                if bytes(dev.id()).decode("utf-8", errors="ignore") == device_id:
                    return dev
        return QMediaDevices.defaultAudioOutput()

    def _init_sink(self) -> None:
        if self._sink is not None:
            try:
                self._sink.stop()
            except Exception:
                pass
            self._sink = None
        dev = self._resolve_device(self._device_id)
        if dev.isNull():
            self._started = False
            return
        fmt = self._build_format()
        self._sink = QAudioSink(dev, fmt, self)
        self._sink.setBufferSize(SAMPLE_RATE * FRAME_BYTES // 12)  # ~83 ms hardware buffer
        self._sink.start(self._ring)
        self._started = True

    @property
    def is_ready(self) -> bool:
        return self._started and self._sink is not None

    def list_devices(self) -> list[dict[str, Any]]:
        default_id = bytes(QMediaDevices.defaultAudioOutput().id()).decode("utf-8", errors="ignore")
        active = self._device_id or default_id
        out = [{"id": "", "name": "System Default", "active": self._device_id == ""}]
        for dev in QMediaDevices.audioOutputs():
            did = bytes(dev.id()).decode("utf-8", errors="ignore")
            out.append({
                "id": did,
                "name": dev.description(),
                "active": did == active and self._device_id != "",
            })
        return out

    def set_device(self, device_id: str) -> None:
        self._device_id = device_id or ""
        self._ring.flush()
        self._init_sink()

    def set_volume(self, vol: int) -> None:
        self._ring.set_volume(vol)

    def set_muted(self, muted: bool) -> None:
        self._ring.set_muted(muted)

    def set_channel_mode(self, mode: str) -> None:
        self._ring.set_channel_mode(mode)

    def push_pcm(self, raw_bytes: bytes) -> None:
        self._ring.push_pcm(raw_bytes)

    def on_pause(self) -> None:
        self._ring.set_paused(True)

    def on_resume(self) -> None:
        self._ring.set_paused(False)

    def on_flush(self) -> None:
        self._ring.flush()

    def _emit_levels(self) -> None:
        l, r = self._ring.get_levels()
        self.levelsUpdated.emit(l, r)

    def shutdown(self) -> None:
        self._meter_timer.stop()
        self._ring.flush()
        if self._sink is not None:
            try:
                self._sink.stop()
            except Exception:
                pass
            self._sink = None

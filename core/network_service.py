from __future__ import annotations

import os
import re
import socket
import threading
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Any

import requests
from PySide6.QtCore import QObject, Property, Signal, Slot

from core.library_manager import AUDIO_EXTS, VIDEO_EXTS


SSDP_ADDR = ("239.255.255.250", 1900)
SSDP_MSEARCH = (
    "M-SEARCH * HTTP/1.1\r\n"
    "HOST: 239.255.255.250:1900\r\n"
    "MAN: \"ssdp:discover\"\r\n"
    "MX: 2\r\n"
    "ST: urn:schemas-upnp-org:device:MediaServer:1\r\n\r\n"
).encode("utf-8")


class NetworkService(QObject):
    devicesChanged = Signal()
    smbItemsChanged = Signal()
    scanningChanged = Signal()
    statusMessage = Signal(str)

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._devices: list[dict[str, Any]] = []
        self._smb_items: list[dict[str, Any]] = []
        self._current_smb_path = ""
        self._scanning = False

    @Property("QVariantList", notify=devicesChanged)
    def discoveredDevices(self) -> list[dict[str, Any]]:
        return self._devices

    @Property("QVariantList", notify=smbItemsChanged)
    def smbItems(self) -> list[dict[str, Any]]:
        return self._smb_items

    @Property(str, notify=smbItemsChanged)
    def currentSmbPath(self) -> str:
        return self._current_smb_path

    @Property(bool, notify=scanningChanged)
    def isScanning(self) -> bool:
        return self._scanning

    @Slot()
    def discoverDlnaDevices(self) -> None:
        if self._scanning:
            return

        def _worker() -> None:
            self._scanning = True
            self.scanningChanged.emit()
            found: dict[str, dict[str, Any]] = {}
            try:
                sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM, socket.IPPROTO_UDP)
                sock.settimeout(2.5)
                sock.sendto(SSDP_MSEARCH, SSDP_ADDR)
                while True:
                    try:
                        data, addr = sock.recvfrom(4096)
                    except socket.timeout:
                        break
                    text = data.decode("utf-8", errors="ignore")
                    loc_m = re.search(r"LOCATION:\s*(.+)", text, re.IGNORECASE)
                    if not loc_m:
                        continue
                    location = loc_m.group(1).strip()
                    if location in found:
                        continue
                    name = f"DLNA Media Server ({addr[0]})"
                    manufacturer = "UPnP / DLNA"
                    try:
                        resp = requests.get(location, timeout=2.5)
                        if resp.status_code == 200:
                            root = ET.fromstring(resp.content)
                            for elem in root.iter():
                                tag = elem.tag.split("}")[-1]
                                if tag == "friendlyName" and elem.text:
                                    name = elem.text.strip()
                                elif tag == "manufacturer" and elem.text:
                                    manufacturer = elem.text.strip()
                    except Exception:
                        pass
                    found[location] = {
                        "name": name,
                        "ip": addr[0],
                        "protocol": "DLNA",
                        "manufacturer": manufacturer,
                        "url": location,
                    }
                sock.close()
                self._devices = list(found.values())
                self.statusMessage.emit(
                    f"Found {len(self._devices)} DLNA device(s)" if self._devices else "No DLNA media servers detected on local LAN"
                )
            except Exception as exc:
                self.statusMessage.emit(f"Network scan error: {exc}")
            finally:
                self._scanning = False
                self.scanningChanged.emit()
                self.devicesChanged.emit()

        threading.Thread(target=_worker, daemon=True).start()

    @Slot(str)
    def browseSmbShare(self, path: str) -> None:
        raw = (path or "").strip()
        if not raw:
            return
        # Convert smb://HOST/Share to Windows UNC \\HOST\Share
        if raw.lower().startswith("smb://"):
            unc = "\\\\" + raw[6:].replace("/", "\\")
        else:
            unc = raw

        def _worker() -> None:
            self._scanning = True
            self.scanningChanged.emit()
            items: list[dict[str, Any]] = []
            try:
                if os.path.isdir(unc):
                    for entry in os.scandir(unc):
                        try:
                            if entry.is_dir():
                                items.append({
                                    "name": entry.name,
                                    "path": entry.path,
                                    "is_dir": True,
                                    "media_type": "folder",
                                })
                            else:
                                ext = Path(entry.name).suffix.lower()
                                if ext in VIDEO_EXTS or ext in AUDIO_EXTS:
                                    items.append({
                                        "name": entry.name,
                                        "path": entry.path,
                                        "is_dir": False,
                                        "media_type": "video" if ext in VIDEO_EXTS else "audio",
                                    })
                        except OSError:
                            continue
                    items.sort(key=lambda x: (not x["is_dir"], x["name"].lower()))
                    self._current_smb_path = unc
                    self.statusMessage.emit(f"Loaded {len(items)} items from {unc}")
                else:
                    self.statusMessage.emit(f"Cannot reach network share: {unc}")
            except Exception as exc:
                self.statusMessage.emit(f"SMB browse error: {exc}")
            finally:
                self._smb_items = items
                self._scanning = False
                self.scanningChanged.emit()
                self.smbItemsChanged.emit()

        threading.Thread(target=_worker, daemon=True).start()

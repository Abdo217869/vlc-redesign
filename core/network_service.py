from __future__ import annotations

import os
import re
import socket
import threading
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Any
from urllib.parse import urljoin

import requests
from PySide6.QtCore import QObject, Property, Qt, Signal, Slot

from core.library_manager import AUDIO_EXTS, VIDEO_EXTS


SSDP_ADDR = ("239.255.255.250", 1900)
SSDP_MSEARCH = (
    "M-SEARCH * HTTP/1.1\r\n"
    "HOST: 239.255.255.250:1900\r\n"
    "MAN: \"ssdp:discover\"\r\n"
    "MX: 2\r\n"
    "ST: urn:schemas-upnp-org:device:MediaServer:1\r\n\r\n"
).encode("utf-8")

SOAP_BROWSE_TEMPLATE = """<?xml version="1.0" encoding="utf-8"?>
<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">
  <s:Body>
    <u:Browse xmlns:u="urn:schemas-upnp-org:service:ContentDirectory:1">
      <ObjectID>{object_id}</ObjectID>
      <BrowseFlag>BrowseDirectChildren</BrowseFlag>
      <Filter>*</Filter>
      <StartingIndex>0</StartingIndex>
      <RequestedCount>200</RequestedCount>
      <SortCriteria></SortCriteria>
    </u:Browse>
  </s:Body>
</s:Envelope>"""


class NetworkService(QObject):
    devicesChanged = Signal()
    dlnaItemsChanged = Signal()
    smbItemsChanged = Signal()
    radioItemsChanged = Signal()
    scanningChanged = Signal()
    statusMessage = Signal(str)

    # Internal thread-safe marshalling signals (never mutate QML-bound lists from worker threads)
    _devicesReady = Signal(list)
    _dlnaItemsReady = Signal(list, list)
    _smbItemsReady = Signal(str, list)
    _radioItemsReady = Signal(list)
    _scanningSet = Signal(bool)

    def __init__(self, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._devices: list[dict[str, Any]] = []
        self._dlna_items: list[dict[str, Any]] = []
        self._dlna_breadcrumbs: list[dict[str, str]] = []
        self._dlna_control_url: str = ""
        self._smb_items: list[dict[str, Any]] = []
        self._current_smb_path = ""
        self._radio_items: list[dict[str, Any]] = []
        self._scanning = False

        self._devicesReady.connect(self._apply_devices, Qt.QueuedConnection)
        self._dlnaItemsReady.connect(self._apply_dlna_items, Qt.QueuedConnection)
        self._smbItemsReady.connect(self._apply_smb_items, Qt.QueuedConnection)
        self._radioItemsReady.connect(self._apply_radio_items, Qt.QueuedConnection)
        self._scanningSet.connect(self._apply_scanning, Qt.QueuedConnection)

    @Slot(list)
    def _apply_devices(self, devices: list[dict[str, Any]]) -> None:
        self._devices = devices
        self.devicesChanged.emit()

    @Slot(list, list)
    def _apply_dlna_items(self, breadcrumbs: list[dict[str, str]], items: list[dict[str, Any]]) -> None:
        self._dlna_breadcrumbs = breadcrumbs
        self._dlna_items = items
        self.dlnaItemsChanged.emit()

    @Slot(str, list)
    def _apply_smb_items(self, path: str, items: list[dict[str, Any]]) -> None:
        self._current_smb_path = path
        self._smb_items = items
        self.smbItemsChanged.emit()

    @Slot(list)
    def _apply_radio_items(self, items: list[dict[str, Any]]) -> None:
        self._radio_items = items
        self.radioItemsChanged.emit()

    @Slot(bool)
    def _apply_scanning(self, val: bool) -> None:
        if val != self._scanning:
            self._scanning = val
            self.scanningChanged.emit()

    @Property("QVariantList", notify=devicesChanged)
    def discoveredDevices(self) -> list[dict[str, Any]]:
        return self._devices

    @Property("QVariantList", notify=dlnaItemsChanged)
    def dlnaItems(self) -> list[dict[str, Any]]:
        return self._dlna_items

    @Property("QVariantList", notify=dlnaItemsChanged)
    def dlnaBreadcrumbs(self) -> list[dict[str, str]]:
        return self._dlna_breadcrumbs

    @Property("QVariantList", notify=smbItemsChanged)
    def smbItems(self) -> list[dict[str, Any]]:
        return self._smb_items

    @Property(str, notify=smbItemsChanged)
    def currentSmbPath(self) -> str:
        return self._current_smb_path

    @Property("QVariantList", notify=radioItemsChanged)
    def radioItems(self) -> list[dict[str, Any]]:
        return self._radio_items

    @Property(bool, notify=scanningChanged)
    def isScanning(self) -> bool:
        return self._scanning

    @Slot()
    def discoverDlnaDevices(self) -> None:
        if self._scanning:
            return

        def _worker() -> None:
            self._scanningSet.emit(True)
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
                    control_url = ""
                    try:
                        resp = requests.get(location, timeout=3.0)
                        if resp.status_code == 200:
                            root = ET.fromstring(resp.content)
                            for elem in root.iter():
                                tag = elem.tag.split("}")[-1]
                                if tag == "friendlyName" and elem.text:
                                    name = elem.text.strip()
                                elif tag == "manufacturer" and elem.text:
                                    manufacturer = elem.text.strip()
                                elif tag == "service":
                                    stype = ""
                                    curl = ""
                                    for ch in elem:
                                        ctag = ch.tag.split("}")[-1]
                                        if ctag == "serviceType" and ch.text:
                                            stype = ch.text.strip()
                                        elif ctag == "controlURL" and ch.text:
                                            curl = ch.text.strip()
                                    if "ContentDirectory" in stype and curl:
                                        control_url = urljoin(location, curl)
                    except Exception:
                        pass
                    found[location] = {
                        "name": name,
                        "ip": addr[0],
                        "protocol": "DLNA",
                        "manufacturer": manufacturer,
                        "url": location,
                        "control_url": control_url,
                    }
                sock.close()
                devices = list(found.values())
                self._devicesReady.emit(devices)
                self.statusMessage.emit(
                    f"Found {len(devices)} DLNA device(s)" if devices else "No DLNA media servers detected on local LAN"
                )
            except Exception as exc:
                self.statusMessage.emit(f"Network scan error: {exc}")
            finally:
                self._scanningSet.emit(False)

        threading.Thread(target=_worker, daemon=True).start()

    @Slot(str, str, str)
    def browseDlna(self, control_url: str, object_id: str = "0", title: str = "Root") -> None:
        """Browse a UPnP/DLNA ContentDirectory via SOAP BrowseDirectChildren."""
        ctrl = (control_url or self._dlna_control_url or "").strip()
        if not ctrl:
            self.statusMessage.emit("DLNA server has no ContentDirectory control URL")
            return
        self._dlna_control_url = ctrl
        prev_crumbs = list(self._dlna_breadcrumbs)

        def _worker() -> None:
            self._scanningSet.emit(True)
            items: list[dict[str, Any]] = []
            try:
                body = SOAP_BROWSE_TEMPLATE.format(object_id=object_id)
                headers = {
                    "Content-Type": 'text/xml; charset="utf-8"',
                    "SOAPACTION": '"urn:schemas-upnp-org:service:ContentDirectory:1#Browse"',
                }
                resp = requests.post(ctrl, data=body.encode("utf-8"), headers=headers, timeout=6.0)
                if resp.status_code != 200:
                    self.statusMessage.emit(f"DLNA Browse failed (HTTP {resp.status_code})")
                    return

                soap_root = ET.fromstring(resp.content)
                result_xml = ""
                for elem in soap_root.iter():
                    if elem.tag.split("}")[-1] == "Result" and elem.text:
                        result_xml = elem.text
                        break
                if result_xml:
                    didl = ET.fromstring(result_xml.encode("utf-8"))
                    for node in didl:
                        tag = node.tag.split("}")[-1]
                        oid = node.attrib.get("id", "")
                        item_title = ""
                        res_url = ""
                        duration = ""
                        art_uri = ""
                        upnp_class = ""
                        for ch in node:
                            ctag = ch.tag.split("}")[-1]
                            if ctag == "title" and ch.text:
                                item_title = ch.text.strip()
                            elif ctag == "res" and ch.text and not res_url:
                                res_url = ch.text.strip()
                                duration = ch.attrib.get("duration", "")
                            elif ctag == "albumArtURI" and ch.text:
                                art_uri = ch.text.strip()
                            elif ctag == "class" and ch.text:
                                upnp_class = ch.text.strip().lower()
                        if tag == "container":
                            items.append({
                                "id": oid,
                                "name": item_title or oid,
                                "is_dir": True,
                                "media_type": "folder",
                                "url": "",
                                "control_url": ctrl,
                                "duration": "",
                                "thumb_url": art_uri,
                            })
                        elif tag == "item" and res_url:
                            mtype = "audio" if "audio" in upnp_class else "video"
                            items.append({
                                "id": oid,
                                "name": item_title or res_url.split("/")[-1],
                                "is_dir": False,
                                "media_type": mtype,
                                "url": res_url,
                                "control_url": ctrl,
                                "duration": duration,
                                "thumb_url": art_uri,
                            })
                items.sort(key=lambda x: (not x["is_dir"], x["name"].lower()))

                # Update breadcrumb trail cleanly
                if object_id == "0":
                    crumbs = [{"id": "0", "title": title or "DLNA", "control_url": ctrl}]
                else:
                    existing_pos = next((i for i, c in enumerate(prev_crumbs) if c["id"] == object_id), -1)
                    if existing_pos >= 0:
                        crumbs = prev_crumbs[: existing_pos + 1]
                    else:
                        crumbs = prev_crumbs + [{"id": object_id, "title": title or object_id, "control_url": ctrl}]

                self._dlnaItemsReady.emit(crumbs, items)
                self.statusMessage.emit(f"Loaded {len(items)} DLNA item(s)")
            except Exception as exc:
                self.statusMessage.emit(f"DLNA browse error: {exc}")
            finally:
                self._scanningSet.emit(False)

        threading.Thread(target=_worker, daemon=True).start()

    @Slot()
    def clearDlnaBrowser(self) -> None:
        self._dlnaItemsReady.emit([], [])

    @Slot(str)
    def browseSmbShare(self, path: str) -> None:
        raw = (path or "").strip()
        if not raw:
            return
        if raw.lower().startswith("smb://"):
            unc = "\\\\" + raw[6:].replace("/", "\\")
        else:
            unc = raw

        def _worker() -> None:
            self._scanningSet.emit(True)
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
                    self._smbItemsReady.emit(unc, items)
                    self.statusMessage.emit(f"Loaded {len(items)} items from {unc}")
                else:
                    self.statusMessage.emit(f"Cannot reach network share: {unc}")
            except Exception as exc:
                self.statusMessage.emit(f"SMB browse error: {exc}")
            finally:
                self._scanningSet.emit(False)

        threading.Thread(target=_worker, daemon=True).start()

    @Slot()
    def discoverIcecastRadio(self) -> None:
        """Load Icecast internet radio directory via libVLC's real MediaDiscoverer('icecast')."""
        if self._scanning:
            return

        def _worker() -> None:
            self._scanningSet.emit(True)
            items: list[dict[str, Any]] = []
            try:
                from core.vlc_engine import vlc as vlc_mod
                if vlc_mod is None:
                    return
                inst = vlc_mod.Instance("--quiet")
                md = inst.media_discoverer_new("icecast")
                if md is None:
                    return
                md.start()
                import time as _t
                _t.sleep(2.5)
                ml = md.media_list()
                if ml is not None:
                    ml.lock()
                    try:
                        for i in range(min(ml.count(), 80)):
                            m = ml.item_at_index(i)
                            if m is None:
                                continue
                            mrl = m.get_mrl() or ""
                            title = m.get_meta(vlc_mod.Meta.Title) or mrl
                            genre = m.get_meta(vlc_mod.Meta.Genre) or ""
                            if mrl:
                                items.append({
                                    "title": title,
                                    "genre": genre,
                                    "url": mrl,
                                })
                    finally:
                        ml.unlock()
                md.stop()
                self._radioItemsReady.emit(items)
                self.statusMessage.emit(f"Loaded {len(items)} Icecast stations")
            except Exception as exc:
                self.statusMessage.emit(f"Radio discovery error: {exc}")
            finally:
                self._scanningSet.emit(False)

        threading.Thread(target=_worker, daemon=True).start()

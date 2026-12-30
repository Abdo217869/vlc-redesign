from __future__ import annotations

import os
import re
import shutil
import struct
import threading
from pathlib import Path
from typing import Any

import requests
from PySide6.QtCore import QObject, Property, Qt, Signal, Slot

from core.library_manager import SUBTITLE_EXTS, VIDEO_EXTS


EPISODE_RE = re.compile(r"[Ss](\d{1,2})[Ee](\d{1,2})")
SRT_TIMECODE_RE = re.compile(
    r"(\d{1,2}):(\d{2}):(\d{2})[,.](\d{3})\s*-->\s*(\d{1,2}):(\d{2}):(\d{2})[,.](\d{3})"
)
VTT_SHORT_TIMECODE_RE = re.compile(
    r"(\d{2}):(\d{2})\.(\d{3})\s*-->\s*(\d{2}):(\d{2})\.(\d{3})"
)


def compute_opensubtitles_hash(file_path: str) -> str:
    """Compute standard OpenSubtitles 64-bit moviehash (size + first 64KB + last 64KB)."""
    try:
        longlongformat = "<q"
        bytesize = struct.calcsize(longlongformat)
        fsize = os.path.getsize(file_path)
        if fsize < 65536 * 2:
            return ""
        h = fsize
        with open(file_path, "rb") as f:
            for _ in range(65536 // bytesize):
                buf = f.read(bytesize)
                (val,) = struct.unpack(longlongformat, buf)
                h = (h + val) & 0xFFFFFFFFFFFFFFFF
            f.seek(max(0, fsize - 65536), 0)
            for _ in range(65536 // bytesize):
                buf = f.read(bytesize)
                (val,) = struct.unpack(longlongformat, buf)
                h = (h + val) & 0xFFFFFFFFFFFFFFFF
        return f"{h:016x}"
    except Exception:
        return ""


def parse_subtitle_cues(file_path: str, max_cues: int = 1200) -> list[dict[str, int]]:
    """Parse .srt or .vtt timestamps into [{start_ms, end_ms}] for seekbar timeline overlay."""
    if not file_path or not os.path.isfile(file_path):
        return []
    raw_bytes = Path(file_path).read_bytes()
    text = ""
    for enc in ("utf-8-sig", "utf-8", "cp1256", "cp1252", "latin-1"):
        try:
            text = raw_bytes.decode(enc)
            break
        except UnicodeDecodeError:
            continue
    cues: list[dict[str, int]] = []
    for line in text.splitlines():
        m = SRT_TIMECODE_RE.search(line)
        if m:
            h1, m1, s1, ms1, h2, m2, s2, ms2 = map(int, m.groups())
            start = ((h1 * 3600 + m1 * 60 + s1) * 1000) + ms1
            end = ((h2 * 3600 + m2 * 60 + s2) * 1000) + ms2
            cues.append({"start_ms": start, "end_ms": max(start + 200, end)})
        else:
            m2_match = VTT_SHORT_TIMECODE_RE.search(line)
            if m2_match:
                m1, s1, ms1, m2, s2, ms2 = map(int, m2_match.groups())
                start = ((m1 * 60 + s1) * 1000) + ms1
                end = ((m2 * 60 + s2) * 1000) + ms2
                cues.append({"start_ms": start, "end_ms": max(start + 200, end)})
        if len(cues) >= max_cues:
            break
    return cues


class SubtitlesService(QObject):
    searchResultsChanged = Signal()
    busyChanged = Signal()
    statusMessage = Signal(str)
    subtitleDownloaded = Signal(str)
    batchCompleted = Signal(int, str)

    # Internal thread-safe marshalling signals
    _resultsReady = Signal(list)
    _busySet = Signal(bool)

    def __init__(self, data_dir: Path, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._subs_dir = data_dir / "subtitles"
        self._subs_dir.mkdir(parents=True, exist_ok=True)
        self._results: list[dict[str, Any]] = []
        self._busy = False

        self._resultsReady.connect(self._apply_results, Qt.QueuedConnection)
        self._busySet.connect(self._apply_busy, Qt.QueuedConnection)

    @Slot(list)
    def _apply_results(self, results: list[dict[str, Any]]) -> None:
        self._results = results
        self.searchResultsChanged.emit()

    @Slot(bool)
    def _apply_busy(self, val: bool) -> None:
        if val != self._busy:
            self._busy = val
            self.busyChanged.emit()

    @Property("QVariantList", notify=searchResultsChanged)
    def searchResults(self) -> list[dict[str, Any]]:
        return self._results

    @Property(bool, notify=busyChanged)
    def isBusy(self) -> bool:
        return self._busy

    @Slot(str, str, str, str)
    def searchOpenSubtitles(
        self,
        query: str,
        language: str = "en",
        api_key: str = "",
        local_media_path: str = "",
    ) -> None:
        """Official OpenSubtitles REST API v1 only (moviehash first for local files, then query)."""
        key = (api_key or "").strip()
        q = (query or "").strip()
        if not key:
            self._resultsReady.emit([])
            self.statusMessage.emit(
                "OpenSubtitles API key required — add your free key in Settings > Subtitles (api.opensubtitles.com)."
            )
            return
        if not q and not (local_media_path and os.path.isfile(local_media_path)):
            return

        def _worker() -> None:
            self._busySet.emit(True)
            results: list[dict[str, Any]] = []
            try:
                headers = {
                    "Api-Key": key,
                    "User-Agent": "VLCRedesign/1.0",
                    "Accept": "application/json",
                }
                def _parse_v1(payload: dict[str, Any], matched_by: str) -> list[dict[str, Any]]:
                    out = []
                    for item in payload.get("data", [])[:25]:
                        attrs = item.get("attributes", {})
                        files = attrs.get("files", [])
                        if not files:
                            continue
                        f0 = files[0]
                        out.append({
                            "id": str(f0.get("file_id", "")),
                            "title": attrs.get("release") or f0.get("file_name") or q,
                            "language": attrs.get("language", language),
                            "downloads": int(attrs.get("download_count", 0)),
                            "matched_by": matched_by,
                            "source": "opensubtitles_v1",
                            "api_key": key,
                        })
                    return out

                # 1) Try exact moviehash match first for local files
                if local_media_path and os.path.isfile(local_media_path):
                    mhash = compute_opensubtitles_hash(local_media_path)
                    if mhash:
                        resp = requests.get(
                            "https://api.opensubtitles.com/api/v1/subtitles",
                            params={"moviehash": mhash, "languages": language or "en"},
                            headers=headers,
                            timeout=12,
                        )
                        if resp.status_code == 200:
                            results = _parse_v1(resp.json(), "hash")

                # 2) Fallback / supplement with text query
                if not results and q:
                    resp = requests.get(
                        "https://api.opensubtitles.com/api/v1/subtitles",
                        params={"query": q, "languages": language or "en"},
                        headers=headers,
                        timeout=12,
                    )
                    if resp.status_code == 200:
                        results = _parse_v1(resp.json(), "query")
                    else:
                        self.statusMessage.emit(f"OpenSubtitles API returned HTTP {resp.status_code}")

                if results:
                    self.statusMessage.emit(f"Found {len(results)} subtitles on OpenSubtitles")
                elif q:
                    self.statusMessage.emit("No matching subtitles found on OpenSubtitles")
            except Exception as exc:
                self.statusMessage.emit(f"OpenSubtitles search error: {exc}")
            finally:
                self._resultsReady.emit(results)
                self._busySet.emit(False)

        threading.Thread(target=_worker, daemon=True).start()

    @Slot("QVariantMap")
    def downloadSubtitle(self, item: dict[str, Any]) -> None:
        if hasattr(item, "toVariant"):
            item = item.toVariant()

        def _worker() -> None:
            self._busySet.emit(True)
            try:
                title = re.sub(r'[<>:"/\\|?*]', "_", str(item.get("title", "subtitle")))
                if not title.lower().endswith((".srt", ".vtt", ".ass")):
                    title += ".srt"
                out_path = self._subs_dir / title
                key = str(item.get("api_key") or "").strip()
                if not key:
                    self.statusMessage.emit("OpenSubtitles API key required for download")
                    return
                r = requests.post(
                    "https://api.opensubtitles.com/api/v1/download",
                    json={"file_id": int(item["id"])},
                    headers={
                        "Api-Key": key,
                        "User-Agent": "VLCRedesign/1.0",
                        "Accept": "application/json",
                        "Content-Type": "application/json",
                    },
                    timeout=12,
                )
                if r.status_code == 200 and r.json().get("link"):
                    dl = requests.get(r.json()["link"], timeout=15)
                    out_path.write_bytes(dl.content)
                    self.subtitleDownloaded.emit(str(out_path))
                    self.statusMessage.emit(f"Downloaded: {out_path.name}")
                else:
                    self.statusMessage.emit(f"Download failed (HTTP {r.status_code})")
            except Exception as exc:
                self.statusMessage.emit(f"Subtitle download error: {exc}")
            finally:
                self._busySet.emit(False)

        threading.Thread(target=_worker, daemon=True).start()

    @Slot(str, result="QVariantList")
    def parseTimeline(self, sub_path: str) -> list[dict[str, int]]:
        return parse_subtitle_cues(sub_path)

    @Slot(str, str, result=int)
    def matchSubtitlesInFolder(self, media_folder: str, subtitle_folder: str = "") -> int:
        media_dir = Path(media_folder)
        sub_dir = Path(subtitle_folder) if subtitle_folder else media_dir
        if not media_dir.is_dir() or not sub_dir.is_dir():
            self.batchCompleted.emit(0, "Invalid folder selected")
            return 0

        videos = [p for p in media_dir.iterdir() if p.is_file() and p.suffix.lower() in VIDEO_EXTS]
        subs = [p for p in sub_dir.iterdir() if p.is_file() and p.suffix.lower() in SUBTITLE_EXTS]
        matched = 0

        for vid in videos:
            vid_stem = vid.stem.lower()
            vid_ep = EPISODE_RE.search(vid.stem)
            best_sub = None
            for sub in subs:
                sub_stem = sub.stem.lower()
                if sub_stem == vid_stem or sub_stem.startswith(vid_stem):
                    best_sub = sub
                    break
                if vid_ep:
                    sub_ep = EPISODE_RE.search(sub.stem)
                    if sub_ep and sub_ep.groups() == vid_ep.groups():
                        best_sub = sub
                        break
            if best_sub:
                target = vid.with_suffix(best_sub.suffix)
                if target.resolve() != best_sub.resolve():
                    try:
                        shutil.copy2(best_sub, target)
                    except Exception:
                        continue
                matched += 1

        msg = f"Matched {matched} of {len(videos)} videos with subtitles"
        self.batchCompleted.emit(matched, msg)
        return matched

    @Slot("QVariantList", str, result=int)
    def matchSubtitlesToPlaylist(self, media_paths: list[str], subtitle_folder: str) -> int:
        if hasattr(media_paths, "toVariant"):
            media_paths = media_paths.toVariant()
        sub_dir = Path(subtitle_folder)
        if not sub_dir.is_dir():
            self.batchCompleted.emit(0, "Invalid subtitle folder")
            return 0
        subs = [p for p in sub_dir.iterdir() if p.is_file() and p.suffix.lower() in SUBTITLE_EXTS]
        matched = 0
        for mp in media_paths or []:
            vid = Path(str(mp))
            if not vid.is_file():
                continue
            vid_ep = EPISODE_RE.search(vid.stem)
            best_sub = None
            for sub in subs:
                if sub.stem.lower().startswith(vid.stem.lower()):
                    best_sub = sub
                    break
                if vid_ep:
                    sub_ep = EPISODE_RE.search(sub.stem)
                    if sub_ep and sub_ep.groups() == vid_ep.groups():
                        best_sub = sub
                        break
            if best_sub:
                target = vid.with_suffix(best_sub.suffix)
                if target.resolve() != best_sub.resolve():
                    try:
                        shutil.copy2(best_sub, target)
                    except Exception:
                        continue
                matched += 1
        msg = f"Matched {matched} playlist items with subtitles"
        self.batchCompleted.emit(matched, msg)
        return matched

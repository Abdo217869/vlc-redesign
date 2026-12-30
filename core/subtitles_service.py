from __future__ import annotations

import os
import re
import shutil
import threading
from pathlib import Path
from typing import Any

import requests
from PySide6.QtCore import QObject, Property, Signal, Slot

from core.library_manager import SUBTITLE_EXTS, VIDEO_EXTS


EPISODE_RE = re.compile(r"[Ss](\d{1,2})[Ee](\d{1,2})")


class SubtitlesService(QObject):
    searchResultsChanged = Signal()
    busyChanged = Signal()
    statusMessage = Signal(str)
    subtitleDownloaded = Signal(str)
    batchCompleted = Signal(int, str)

    def __init__(self, data_dir: Path, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._subs_dir = data_dir / "subtitles"
        self._subs_dir.mkdir(parents=True, exist_ok=True)
        self._results: list[dict[str, Any]] = []
        self._busy = False

    @Property("QVariantList", notify=searchResultsChanged)
    def searchResults(self) -> list[dict[str, Any]]:
        return self._results

    @Property(bool, notify=busyChanged)
    def isBusy(self) -> bool:
        return self._busy

    @Slot(str, str, str)
    def searchOpenSubtitles(self, query: str, language: str = "en", api_key: str = "") -> None:
        query = (query or "").strip()
        if not query:
            return

        def _worker() -> None:
            self._busy = True
            self.busyChanged.emit()
            results: list[dict[str, Any]] = []
            try:
                headers = {
                    "User-Agent": "VLCRedesign/1.0",
                    "Accept": "application/json",
                }
                if api_key.strip():
                    headers["Api-Key"] = api_key.strip()
                    resp = requests.get(
                        "https://api.opensubtitles.com/api/v1/subtitles",
                        params={"query": query, "languages": language or "en"},
                        headers=headers,
                        timeout=12,
                    )
                    if resp.status_code == 200:
                        payload = resp.json()
                        for item in payload.get("data", [])[:25]:
                            attrs = item.get("attributes", {})
                            files = attrs.get("files", [])
                            if not files:
                                continue
                            f0 = files[0]
                            results.append({
                                "id": str(f0.get("file_id", "")),
                                "title": attrs.get("release") or f0.get("file_name") or query,
                                "language": attrs.get("language", language),
                                "downloads": int(attrs.get("download_count", 0)),
                                "source": "opensubtitles_v1",
                                "download_url": "",
                                "api_key": api_key.strip(),
                            })
                        self.statusMessage.emit(f"Found {len(results)} subtitles on OpenSubtitles")
                    else:
                        self.statusMessage.emit(f"OpenSubtitles API returned HTTP {resp.status_code}")
                else:
                    # Fallback public OpenSubtitles REST search (no key needed for search metadata)
                    lang_map = {"en": "eng", "ar": "ara", "fr": "fre", "es": "spa", "de": "ger"}
                    lang3 = lang_map.get(language.lower(), "eng")
                    url = f"https://rest.opensubtitles.org/search/query-{requests.utils.quote(query)}/sublanguageid-{lang3}"
                    resp = requests.get(url, headers={"User-Agent": "TemporaryUserAgent"}, timeout=12)
                    if resp.status_code == 200:
                        data = resp.json()
                        if isinstance(data, list):
                            for item in data[:25]:
                                results.append({
                                    "id": str(item.get("IDSubtitleFile", "")),
                                    "title": item.get("SubFileName") or item.get("MovieReleaseName") or query,
                                    "language": item.get("LanguageName", language),
                                    "downloads": int(item.get("SubDownloadsCnt", 0) or 0),
                                    "source": "opensubtitles_legacy",
                                    "download_url": item.get("SubDownloadLink", ""),
                                    "api_key": "",
                                })
                        self.statusMessage.emit(
                            f"Found {len(results)} subtitles" if results else "No results. Add an OpenSubtitles API key in Settings > Subtitles for full v1 access."
                        )
                    else:
                        self.statusMessage.emit(
                            f"OpenSubtitles returned HTTP {resp.status_code}. Add a free OpenSubtitles API key in Settings > Subtitles."
                        )
            except Exception as exc:
                self.statusMessage.emit(f"OpenSubtitles search error: {exc}")
            finally:
                self._results = results
                self._busy = False
                self.searchResultsChanged.emit()
                self.busyChanged.emit()

        threading.Thread(target=_worker, daemon=True).start()

    @Slot("QVariantMap")
    def downloadSubtitle(self, item: dict[str, Any]) -> None:
        if hasattr(item, "toVariant"):
            item = item.toVariant()

        def _worker() -> None:
            self._busy = True
            self.busyChanged.emit()
            try:
                src = item.get("source", "")
                title = re.sub(r'[<>:"/\\|?*]', "_", str(item.get("title", "subtitle")))
                if not title.lower().endswith((".srt", ".vtt", ".ass")):
                    title += ".srt"
                out_path = self._subs_dir / title

                if src == "opensubtitles_v1" and item.get("api_key"):
                    r = requests.post(
                        "https://api.opensubtitles.com/api/v1/download",
                        json={"file_id": int(item["id"])},
                        headers={
                            "Api-Key": item["api_key"],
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
                elif item.get("download_url"):
                    import gzip
                    dl = requests.get(item["download_url"], headers={"User-Agent": "TemporaryUserAgent"}, timeout=15)
                    raw = dl.content
                    if raw[:2] == b"\x1f\x8b":
                        raw = gzip.decompress(raw)
                    out_path.write_bytes(raw)
                    self.subtitleDownloaded.emit(str(out_path))
                    self.statusMessage.emit(f"Downloaded: {out_path.name}")
                else:
                    self.statusMessage.emit("No download link available for this item.")
            except Exception as exc:
                self.statusMessage.emit(f"Subtitle download error: {exc}")
            finally:
                self._busy = False
                self.busyChanged.emit()

        threading.Thread(target=_worker, daemon=True).start()

    @Slot(str, str, result=int)
    def matchSubtitlesInFolder(self, media_folder: str, subtitle_folder: str = "") -> int:
        """Auto-match subtitle files to videos in a folder (or across a separate subtitles folder)."""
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

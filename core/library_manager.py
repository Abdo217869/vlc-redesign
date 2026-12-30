from __future__ import annotations

import hashlib
import os
import sqlite3
import threading
import time
from pathlib import Path
from typing import Any, Callable, Optional

from PySide6.QtCore import QObject, Property, Qt, QTimer, Signal, Slot

try:
    import mutagen
except Exception:
    mutagen = None


VIDEO_EXTS = {
    ".mp4", ".mkv", ".avi", ".mov", ".wmv", ".flv", ".webm",
    ".m4v", ".mpg", ".mpeg", ".ts", ".m2ts", ".3gp", ".ogv", ".vob",
}
AUDIO_EXTS = {
    ".mp3", ".flac", ".wav", ".ogg", ".opus", ".aac", ".m4a",
    ".wma", ".alac", ".aiff", ".ape", ".ac3", ".dts",
}
SUBTITLE_EXTS = {".srt", ".vtt", ".ass", ".ssa", ".sub"}


def format_duration_ms(ms: int) -> str:
    if not ms or ms < 0:
        return "00:00"
    total_sec = int(ms // 1000)
    h, rem = divmod(total_sec, 3600)
    m, s = divmod(rem, 60)
    if h > 0:
        return f"{h:02d}:{m:02d}:{s:02d}"
    return f"{m:02d}:{s:02d}"


def format_hms_ms(ms: int) -> str:
    """Figma HUD time: always HH:MM:SS (00:02:10)."""
    total_sec = max(0, int((ms or 0) // 1000))
    h, rem = divmod(total_sec, 3600)
    m, s = divmod(rem, 60)
    return f"{h:02d}:{m:02d}:{s:02d}"


class LibraryManager(QObject):
    libraryChanged = Signal()
    playlistsChanged = Signal()
    bookmarksChanged = Signal()
    networkStreamsChanged = Signal()
    scanStateChanged = Signal()
    scanProgress = Signal(str)

    # Internal queued signals for safe worker-thread -> GUI-thread updates
    _requestLibraryRefresh = Signal()
    _scanStateSet = Signal(bool)

    def __init__(self, data_dir: Path, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._data_dir = data_dir
        self._thumbs_dir = data_dir / "thumbs"
        self._thumbs_dir.mkdir(parents=True, exist_ok=True)
        self._db_path = data_dir / "library.db"
        self._lock = threading.RLock()
        self._scanning = False
        self._search_query = ""
        self._sort_by = "date"  # title | date | duration | recent
        self._thumb_callback: Optional[Callable[[str, int], None]] = None

        # Cached query results (invalidated only when DB / search / sort changes)
        self._cache: dict[str, Any] = {}
        self._playlists_cache: Optional[list[dict[str, Any]]] = None

        # Throttled refresh timer (at most every 500ms during scans)
        self._refresh_pending = False
        self._refresh_timer = QTimer(self)
        self._refresh_timer.setSingleShot(True)
        self._refresh_timer.setInterval(500)
        self._refresh_timer.timeout.connect(self._flush_library_changed)

        self._requestLibraryRefresh.connect(self._schedule_library_changed, Qt.QueuedConnection)
        self._scanStateSet.connect(self._apply_scan_state, Qt.QueuedConnection)

        self._init_db()

    def set_thumbnail_callback(self, cb: Callable[[str, int], None]) -> None:
        self._thumb_callback = cb

    def _invalidate_cache(self) -> None:
        self._cache.clear()

    @Slot()
    def _schedule_library_changed(self) -> None:
        self._invalidate_cache()
        if not self._refresh_timer.isActive():
            self.libraryChanged.emit()
            self._refresh_timer.start()
        else:
            self._refresh_pending = True

    @Slot()
    def _flush_library_changed(self) -> None:
        if self._refresh_pending:
            self._refresh_pending = False
            self._invalidate_cache()
            self.libraryChanged.emit()

    def _emit_library_changed_now(self) -> None:
        self._invalidate_cache()
        self.libraryChanged.emit()

    @Slot(bool)
    def _apply_scan_state(self, val: bool) -> None:
        if val != self._scanning:
            self._scanning = val
            self.scanStateChanged.emit()

    def _connect(self) -> sqlite3.Connection:
        conn = sqlite3.connect(str(self._db_path), timeout=15)
        conn.row_factory = sqlite3.Row
        return conn

    def _init_db(self) -> None:
        with self._lock, self._connect() as conn:
            conn.executescript(
                """
                CREATE TABLE IF NOT EXISTS media_items (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    path TEXT UNIQUE NOT NULL,
                    title TEXT NOT NULL,
                    media_type TEXT NOT NULL,
                    artist TEXT DEFAULT '',
                    album TEXT DEFAULT '',
                    genre TEXT DEFAULT '',
                    duration_ms INTEGER DEFAULT 0,
                    file_size INTEGER DEFAULT 0,
                    added_at REAL DEFAULT 0,
                    last_played_at REAL DEFAULT 0,
                    resume_pos_ms INTEGER DEFAULT 0,
                    play_count INTEGER DEFAULT 0,
                    thumb_path TEXT DEFAULT ''
                );

                CREATE TABLE IF NOT EXISTS playlists (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    name TEXT NOT NULL,
                    description TEXT DEFAULT '',
                    accent_color TEXT DEFAULT '#FF8800',
                    created_at REAL DEFAULT 0
                );

                CREATE TABLE IF NOT EXISTS playlist_items (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    playlist_id INTEGER NOT NULL,
                    media_path TEXT NOT NULL,
                    position INTEGER DEFAULT 0,
                    FOREIGN KEY(playlist_id) REFERENCES playlists(id) ON DELETE CASCADE
                );

                CREATE TABLE IF NOT EXISTS bookmarks (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    media_path TEXT NOT NULL,
                    position_ms INTEGER NOT NULL,
                    label TEXT DEFAULT '',
                    created_at REAL DEFAULT 0
                );

                CREATE TABLE IF NOT EXISTS network_streams (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    url TEXT UNIQUE NOT NULL,
                    title TEXT NOT NULL,
                    protocol TEXT DEFAULT 'HTTP',
                    last_played_at REAL DEFAULT 0,
                    is_saved INTEGER DEFAULT 0
                );
                """
            )
            conn.commit()

    @Property(bool, notify=scanStateChanged)
    def isScanning(self) -> bool:
        return self._scanning

    @Property(str, notify=libraryChanged)
    def searchQuery(self) -> str:
        return self._search_query

    @searchQuery.setter
    def searchQuery(self, q: str) -> None:
        q = (q or "").strip()
        if q != self._search_query:
            self._search_query = q
            self._emit_library_changed_now()

    @Property(str, notify=libraryChanged)
    def sortBy(self) -> str:
        return self._sort_by

    @sortBy.setter
    def sortBy(self, value: str) -> None:
        if value in ("title", "date", "duration", "recent") and value != self._sort_by:
            self._sort_by = value
            self._emit_library_changed_now()

    def _row_to_dict(self, row: sqlite3.Row) -> dict[str, Any]:
        d = dict(row)
        dur = int(d.get("duration_ms") or 0)
        pos = int(d.get("resume_pos_ms") or 0)
        d["duration_str"] = format_duration_ms(dur)
        d["resume_str"] = format_duration_ms(pos)
        d["progress"] = (pos / dur) if dur > 0 and pos > 0 else 0.0
        tp = d.get("thumb_path") or ""
        d["thumb_url"] = Path(tp).as_uri() if tp and os.path.exists(tp) else ""
        return d

    def _order_clause(self) -> str:
        if self._sort_by == "title":
            return "ORDER BY LOWER(title) ASC"
        if self._sort_by == "duration":
            return "ORDER BY duration_ms DESC, LOWER(title) ASC"
        if self._sort_by == "recent":
            return "ORDER BY last_played_at DESC, added_at DESC"
        return "ORDER BY added_at DESC, LOWER(title) ASC"

    def _filter_query(self, media_type: str | None = None, limit: int = 500) -> list[dict[str, Any]]:
        clauses = []
        params: list[Any] = []
        if media_type:
            clauses.append("media_type = ?")
            params.append(media_type)
        if self._search_query:
            clauses.append("(LOWER(title) LIKE ? OR LOWER(artist) LIKE ? OR LOWER(album) LIKE ? OR LOWER(genre) LIKE ?)")
            like = f"%{self._search_query.lower()}%"
            params.extend([like, like, like, like])
        where = f"WHERE {' AND '.join(clauses)}" if clauses else ""
        sql = f"SELECT * FROM media_items {where} {self._order_clause()} LIMIT ?"
        params.append(limit)
        with self._lock, self._connect() as conn:
            rows = conn.execute(sql, params).fetchall()
        return [self._row_to_dict(r) for r in rows]

    @Property("QVariantList", notify=libraryChanged)
    def videos(self) -> list[dict[str, Any]]:
        if "videos" not in self._cache:
            self._cache["videos"] = self._filter_query("video")
        return self._cache["videos"]

    @Property("QVariantList", notify=libraryChanged)
    def songs(self) -> list[dict[str, Any]]:
        if "songs" not in self._cache:
            self._cache["songs"] = self._filter_query("audio")
        return self._cache["songs"]

    @Property("QVariantList", notify=libraryChanged)
    def albums(self) -> list[dict[str, Any]]:
        if "albums" not in self._cache:
            songs = self._filter_query("audio", limit=2000)
            grouped: dict[str, dict[str, Any]] = {}
            for s in songs:
                alb = s.get("album") or "Unknown Album"
                entry = grouped.setdefault(alb, {
                    "name": alb,
                    "artist": s.get("artist") or "Unknown Artist",
                    "count": 0,
                    "thumb_url": s.get("thumb_url") or "",
                    "tracks": [],
                })
                entry["count"] += 1
                if not entry["thumb_url"] and s.get("thumb_url"):
                    entry["thumb_url"] = s["thumb_url"]
                entry["tracks"].append(s)
            self._cache["albums"] = sorted(grouped.values(), key=lambda x: x["name"].lower())
        return self._cache["albums"]

    @Property("QVariantList", notify=libraryChanged)
    def artists(self) -> list[dict[str, Any]]:
        if "artists" not in self._cache:
            songs = self._filter_query("audio", limit=2000)
            grouped: dict[str, dict[str, Any]] = {}
            for s in songs:
                art = s.get("artist") or "Unknown Artist"
                entry = grouped.setdefault(art, {
                    "name": art,
                    "count": 0,
                    "thumb_url": s.get("thumb_url") or "",
                    "tracks": [],
                })
                entry["count"] += 1
                if not entry["thumb_url"] and s.get("thumb_url"):
                    entry["thumb_url"] = s["thumb_url"]
                entry["tracks"].append(s)
            self._cache["artists"] = sorted(grouped.values(), key=lambda x: x["name"].lower())
        return self._cache["artists"]

    @Property("QVariantList", notify=libraryChanged)
    def genres(self) -> list[dict[str, Any]]:
        if "genres" not in self._cache:
            songs = self._filter_query("audio", limit=2000)
            grouped: dict[str, dict[str, Any]] = {}
            for s in songs:
                gen = s.get("genre") or "Other"
                entry = grouped.setdefault(gen, {
                    "name": gen,
                    "count": 0,
                    "tracks": [],
                })
                entry["count"] += 1
                entry["tracks"].append(s)
            self._cache["genres"] = sorted(grouped.values(), key=lambda x: x["name"].lower())
        return self._cache["genres"]

    @Property("QVariantList", notify=libraryChanged)
    def continueWatching(self) -> list[dict[str, Any]]:
        if "continueWatching" not in self._cache:
            with self._lock, self._connect() as conn:
                rows = conn.execute(
                    """
                    SELECT * FROM media_items
                    WHERE resume_pos_ms > 3000 AND (duration_ms = 0 OR resume_pos_ms < duration_ms * 0.95)
                    ORDER BY last_played_at DESC LIMIT 12
                    """
                ).fetchall()
            self._cache["continueWatching"] = [self._row_to_dict(r) for r in rows]
        return self._cache["continueWatching"]

    @Property("QVariantList", notify=libraryChanged)
    def recentlyAdded(self) -> list[dict[str, Any]]:
        if "recentlyAdded" not in self._cache:
            with self._lock, self._connect() as conn:
                rows = conn.execute(
                    "SELECT * FROM media_items ORDER BY added_at DESC LIMIT 16"
                ).fetchall()
            self._cache["recentlyAdded"] = [self._row_to_dict(r) for r in rows]
        return self._cache["recentlyAdded"]

    @Property("QVariantList", notify=libraryChanged)
    def recents(self) -> list[dict[str, Any]]:
        if "recents" not in self._cache:
            with self._lock, self._connect() as conn:
                rows = conn.execute(
                    "SELECT * FROM media_items WHERE last_played_at > 0 ORDER BY last_played_at DESC LIMIT 50"
                ).fetchall()
            self._cache["recents"] = [self._row_to_dict(r) for r in rows]
        return self._cache["recents"]

    @Property("QVariantList", notify=playlistsChanged)
    def playlists(self) -> list[dict[str, Any]]:
        if self._playlists_cache is not None:
            return self._playlists_cache
        with self._lock, self._connect() as conn:
            pl_rows = conn.execute("SELECT * FROM playlists ORDER BY created_at DESC").fetchall()
            result = []
            for pl in pl_rows:
                items = conn.execute(
                    """
                    SELECT pi.media_path, m.title, m.media_type, m.artist, m.duration_ms, m.thumb_path
                    FROM playlist_items pi
                    LEFT JOIN media_items m ON m.path = pi.media_path
                    WHERE pi.playlist_id = ?
                    ORDER BY pi.position ASC, pi.id ASC
                    """,
                    (pl["id"],),
                ).fetchall()
                item_list = []
                for it in items:
                    mp = it["media_path"]
                    tp = it["thumb_path"] or ""
                    item_list.append({
                        "path": mp,
                        "title": it["title"] or Path(mp).stem,
                        "media_type": it["media_type"] or ("audio" if Path(mp).suffix.lower() in AUDIO_EXTS else "video"),
                        "artist": it["artist"] or "",
                        "duration_ms": int(it["duration_ms"] or 0),
                        "duration_str": format_duration_ms(int(it["duration_ms"] or 0)),
                        "thumb_url": Path(tp).as_uri() if tp and os.path.exists(tp) else "",
                    })
                result.append({
                    "id": pl["id"],
                    "name": pl["name"],
                    "description": pl["description"] or "",
                    "accent_color": pl["accent_color"] or "#FF8800",
                    "count": len(item_list),
                    "items": item_list,
                })
        self._playlists_cache = result
        return result

    @Property("QVariantList", notify=networkStreamsChanged)
    def networkStreams(self) -> list[dict[str, Any]]:
        with self._lock, self._connect() as conn:
            rows = conn.execute(
                "SELECT * FROM network_streams ORDER BY is_saved DESC, last_played_at DESC LIMIT 60"
            ).fetchall()
        return [dict(r) for r in rows]

    # --- Indexing & Metadata ---
    def _extract_audio_meta(self, path: str) -> tuple[str, str, str, str, int, str]:
        p = Path(path)
        title = p.stem
        artist = ""
        album = ""
        genre = ""
        dur_ms = 0
        thumb_path = ""
        if mutagen is not None:
            try:
                mf = mutagen.File(path)
                if mf is not None:
                    if hasattr(mf, "info") and getattr(mf.info, "length", 0):
                        dur_ms = int(mf.info.length * 1000)
                    tags = mf.tags
                    if tags:
                        def _first(keys: list[str]) -> str:
                            for k in keys:
                                if k in tags:
                                    val = tags[k]
                                    if isinstance(val, list) and val:
                                        return str(val[0])
                                    if hasattr(val, "text") and val.text:
                                        return str(val.text[0])
                                    return str(val)
                            return ""
                        t = _first(["TIT2", "title", "\xa9nam"])
                        if t:
                            title = t
                        artist = _first(["TPE1", "artist", "\xa9ART"])
                        album = _first(["TALB", "album", "\xa9alb"])
                        genre = _first(["TCON", "genre", "\xa9gen"])
                        art_bytes = None
                        for k in list(tags.keys()):
                            if str(k).startswith("APIC"):
                                art_bytes = tags[k].data
                                break
                        if art_bytes is None and "covr" in tags and tags["covr"]:
                            art_bytes = bytes(tags["covr"][0])
                        if art_bytes is None and hasattr(mf, "pictures") and mf.pictures:
                            art_bytes = mf.pictures[0].data
                        if art_bytes:
                            h = hashlib.md5(path.encode("utf-8", errors="ignore")).hexdigest()
                            tp = self._thumbs_dir / f"art_{h}.jpg"
                            if not tp.exists():
                                tp.write_bytes(art_bytes)
                            thumb_path = str(tp)
            except Exception:
                pass
        return title, artist, album, genre, dur_ms, thumb_path

    @Slot(str)
    def upsertMediaFile(self, path: str) -> None:
        if not path:
            return
        if path.startswith(("http://", "https://", "rtsp://")):
            return
        norm = os.path.normpath(path)
        if not os.path.isfile(norm):
            return
        ext = Path(norm).suffix.lower()
        mtype = "audio" if ext in AUDIO_EXTS else "video"

        title = Path(norm).stem
        artist = album = genre = thumb_path = ""
        dur_ms = 0
        if mtype == "audio":
            title, artist, album, genre, dur_ms, thumb_path = self._extract_audio_meta(norm)
        try:
            fsize = os.path.getsize(norm)
        except Exception:
            fsize = 0

        now = time.time()
        with self._lock, self._connect() as conn:
            existing = conn.execute("SELECT id FROM media_items WHERE path = ?", (norm,)).fetchone()
            if existing:
                conn.execute(
                    """
                    UPDATE media_items
                    SET title = ?, artist = COALESCE(NULLIF(?, ''), artist),
                        album = COALESCE(NULLIF(?, ''), album),
                        genre = COALESCE(NULLIF(?, ''), genre),
                        duration_ms = CASE WHEN ? > 0 THEN ? ELSE duration_ms END,
                        thumb_path = CASE WHEN ? != '' THEN ? ELSE thumb_path END,
                        file_size = ?
                    WHERE path = ?
                    """,
                    (title, artist, album, genre, dur_ms, dur_ms, thumb_path, thumb_path, fsize, norm),
                )
            else:
                conn.execute(
                    """
                    INSERT INTO media_items
                    (path, title, media_type, artist, album, genre, duration_ms, file_size, added_at, thumb_path)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                    (norm, title, mtype, artist, album, genre, dur_ms, fsize, now, thumb_path),
                )
            conn.commit()
        self._requestLibraryRefresh.emit()

    @Slot("QVariantList")
    def scanFolders(self, folders: list[str]) -> None:
        if hasattr(folders, "toVariant"):
            folders = folders.toVariant()
        folder_list = [str(f) for f in (folders or []) if f and os.path.isdir(str(f))]
        if not folder_list or self._scanning:
            return

        def _worker() -> None:
            self._scanStateSet.emit(True)
            count = 0
            videos_needing_meta: list[str] = []
            try:
                for root_folder in folder_list:
                    for dirpath, _, filenames in os.walk(root_folder):
                        for fn in filenames:
                            ext = os.path.splitext(fn)[1].lower()
                            if ext in VIDEO_EXTS or ext in AUDIO_EXTS:
                                full = os.path.join(dirpath, fn)
                                needs_vid_meta = self._upsert_quiet(full)
                                if needs_vid_meta:
                                    videos_needing_meta.append(os.path.normpath(full))
                                count += 1
                                if count % 25 == 0:
                                    self.scanProgress.emit(f"Indexed {count} files...")
                                    self._requestLibraryRefresh.emit()
                self._requestLibraryRefresh.emit()

                # Background video duration parsing (libVLC local parse) + thumbnail queuing
                if videos_needing_meta:
                    self._parse_videos_metadata(videos_needing_meta)
            finally:
                self._scanStateSet.emit(False)
                self._requestLibraryRefresh.emit()

        threading.Thread(target=_worker, daemon=True).start()

    def _parse_videos_metadata(self, paths: list[str]) -> None:
        try:
            from core.vlc_engine import vlc as vlc_mod
            if vlc_mod is None:
                return
            inst = vlc_mod.Instance("--no-audio", "--no-video", "--quiet")
            for p in paths:
                if not os.path.isfile(p):
                    continue
                try:
                    media = inst.media_new(p)
                    media.parse_with_options(vlc_mod.MediaParseFlag.local, 2000)
                    waited = 0.0
                    while media.get_parsed_status() == vlc_mod.MediaParsedStatus.skipped and waited < 1.5:
                        time.sleep(0.05)
                        waited += 0.05
                    # Give libVLC up to 1.2s to finish local header parse
                    waited = 0.0
                    while media.get_duration() <= 0 and waited < 0.8:
                        time.sleep(0.05)
                        waited += 0.05
                    dur = max(0, int(media.get_duration() or 0))
                    if dur > 0:
                        with self._lock, self._connect() as conn:
                            conn.execute(
                                "UPDATE media_items SET duration_ms = ? WHERE path = ? AND duration_ms <= 0",
                                (dur, p),
                            )
                            conn.commit()
                        self._requestLibraryRefresh.emit()
                    if self._thumb_callback is not None:
                        self._thumb_callback(p, dur)
                except Exception:
                    continue
        except Exception:
            pass

    def _upsert_quiet(self, norm: str) -> bool:
        """Returns True if this is a video missing duration or thumbnail."""
        norm = os.path.normpath(norm)
        ext = Path(norm).suffix.lower()
        mtype = "video" if ext in VIDEO_EXTS else "audio"
        with self._lock, self._connect() as conn:
            existing = conn.execute(
                "SELECT id, duration_ms, thumb_path FROM media_items WHERE path = ?", (norm,)
            ).fetchone()
            if existing:
                return mtype == "video" and (
                    int(existing["duration_ms"] or 0) <= 0
                    or not (existing["thumb_path"] and os.path.exists(existing["thumb_path"]))
                )
        title = Path(norm).stem
        artist = album = genre = thumb_path = ""
        dur_ms = 0
        if mtype == "audio":
            title, artist, album, genre, dur_ms, thumb_path = self._extract_audio_meta(norm)
        try:
            fsize = os.path.getsize(norm)
        except Exception:
            fsize = 0
        with self._lock, self._connect() as conn:
            conn.execute(
                """
                INSERT OR IGNORE INTO media_items
                (path, title, media_type, artist, album, genre, duration_ms, file_size, added_at, thumb_path)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (norm, title, mtype, artist, album, genre, dur_ms, fsize, time.time(), thumb_path),
            )
            conn.commit()
        return mtype == "video"

    # --- Resume Position & History ---
    @Slot(str, int, int, bool, bool)
    def recordPlaybackState(
        self,
        path: str,
        position_ms: int,
        duration_ms: int,
        save_history: bool = True,
        remember_position: bool = True,
    ) -> None:
        if not path:
            return
        if path.startswith(("http://", "https://", "rtsp://")):
            if save_history:
                self.addNetworkStream(path, Path(path).name or path, is_saved=False)
            return
        norm = os.path.normpath(path)
        if not os.path.isfile(norm):
            return
        self._upsert_quiet(norm)
        now = time.time()
        pos_to_save = position_ms if remember_position else 0
        with self._lock, self._connect() as conn:
            if save_history:
                conn.execute(
                    """
                    UPDATE media_items
                    SET last_played_at = ?, play_count = play_count + 1,
                        duration_ms = CASE WHEN ? > 0 THEN ? ELSE duration_ms END,
                        resume_pos_ms = ?
                    WHERE path = ?
                    """,
                    (now, duration_ms, duration_ms, pos_to_save, norm),
                )
            elif remember_position:
                conn.execute(
                    """
                    UPDATE media_items
                    SET duration_ms = CASE WHEN ? > 0 THEN ? ELSE duration_ms END,
                        resume_pos_ms = ?
                    WHERE path = ?
                    """,
                    (duration_ms, duration_ms, pos_to_save, norm),
                )
            conn.commit()
        self._requestLibraryRefresh.emit()

    @Slot(str, int, int)
    def updateResumePosition(self, path: str, position_ms: int, duration_ms: int) -> None:
        if not path or path.startswith(("http://", "https://", "rtsp://")):
            return
        norm = os.path.normpath(path)
        with self._lock, self._connect() as conn:
            conn.execute(
                """
                UPDATE media_items
                SET resume_pos_ms = ?,
                    duration_ms = CASE WHEN ? > 0 THEN ? ELSE duration_ms END,
                    last_played_at = ?
                WHERE path = ?
                """,
                (max(0, position_ms), duration_ms, duration_ms, time.time(), norm),
            )
            conn.commit()
        self._invalidate_cache()

    @Slot(str, result=int)
    def getResumePosition(self, path: str) -> int:
        if not path or path.startswith(("http://", "https://", "rtsp://")):
            return 0
        norm = os.path.normpath(path)
        with self._lock, self._connect() as conn:
            row = conn.execute(
                "SELECT resume_pos_ms, duration_ms FROM media_items WHERE path = ?",
                (norm,),
            ).fetchone()
        if not row:
            return 0
        pos = int(row["resume_pos_ms"] or 0)
        dur = int(row["duration_ms"] or 0)
        if dur > 0 and pos >= dur * 0.96:
            return 0
        return pos

    @Slot(str, str)
    def saveThumbForMedia(self, path: str, thumb_file: str) -> None:
        if not path or not thumb_file or not os.path.exists(thumb_file):
            return
        norm = os.path.normpath(path)
        with self._lock, self._connect() as conn:
            conn.execute("UPDATE media_items SET thumb_path = ? WHERE path = ?", (thumb_file, norm))
            conn.commit()
        self._requestLibraryRefresh.emit()

    @Slot()
    def clearHistory(self) -> None:
        with self._lock, self._connect() as conn:
            conn.execute("UPDATE media_items SET last_played_at = 0, resume_pos_ms = 0, play_count = 0")
            conn.commit()
        self._emit_library_changed_now()

    # --- Playlists ---
    @Slot(str, str, str, "QVariantList", result=int)
    def createPlaylist(self, name: str, description: str = "", accent_color: str = "#FF8800", paths: list[str] | None = None) -> int:
        if hasattr(paths, "toVariant"):
            paths = paths.toVariant()
        name = (name or "").strip() or "New Playlist"
        with self._lock, self._connect() as conn:
            cur = conn.execute(
                "INSERT INTO playlists (name, description, accent_color, created_at) VALUES (?, ?, ?, ?)",
                (name, description or "", accent_color or "#FF8800", time.time()),
            )
            pid = int(cur.lastrowid)
            for idx, p in enumerate(paths or []):
                conn.execute(
                    "INSERT INTO playlist_items (playlist_id, media_path, position) VALUES (?, ?, ?)",
                    (pid, str(p), idx),
                )
            conn.commit()
        self._playlists_cache = None
        self.playlistsChanged.emit()
        return pid

    @Slot(int, str)
    def addToPlaylist(self, playlist_id: int, media_path: str) -> None:
        if not media_path:
            return
        with self._lock, self._connect() as conn:
            row = conn.execute(
                "SELECT COALESCE(MAX(position), -1) + 1 AS nxt FROM playlist_items WHERE playlist_id = ?",
                (playlist_id,),
            ).fetchone()
            conn.execute(
                "INSERT INTO playlist_items (playlist_id, media_path, position) VALUES (?, ?, ?)",
                (playlist_id, media_path, int(row["nxt"])),
            )
            conn.commit()
        self._playlists_cache = None
        self.playlistsChanged.emit()

    @Slot(int, str)
    def removeFromPlaylist(self, playlist_id: int, media_path: str) -> None:
        with self._lock, self._connect() as conn:
            conn.execute(
                "DELETE FROM playlist_items WHERE playlist_id = ? AND media_path = ?",
                (playlist_id, media_path),
            )
            conn.commit()
        self._playlists_cache = None
        self.playlistsChanged.emit()

    @Slot(int)
    def deletePlaylist(self, playlist_id: int) -> None:
        with self._lock, self._connect() as conn:
            conn.execute("DELETE FROM playlist_items WHERE playlist_id = ?", (playlist_id,))
            conn.execute("DELETE FROM playlists WHERE id = ?", (playlist_id,))
            conn.commit()
        self._playlists_cache = None
        self.playlistsChanged.emit()

    @Slot(int, str, result=bool)
    def exportPlaylist(self, playlist_id: int, target_file: str) -> bool:
        """Export a playlist to .m3u8 or .xspf."""
        pl = next((p for p in self.playlists if p["id"] == playlist_id), None)
        if not pl or not target_file:
            return False
        return self.exportPathsList([i["path"] for i in pl["items"]], target_file, pl["name"])

    @Slot("QVariantList", str, str, result=bool)
    def exportPathsList(self, paths: list[str], target_file: str, title: str = "VLC Playlist") -> bool:
        if hasattr(paths, "toVariant"):
            paths = paths.toVariant()
        if not target_file or not paths:
            return False
        out = Path(target_file)
        try:
            if out.suffix.lower() == ".xspf":
                from xml.sax.saxutils import escape
                lines = [
                    '<?xml version="1.0" encoding="UTF-8"?>',
                    '<playlist xmlns="http://xspf.org/ns/0/" version="1">',
                    f"  <title>{escape(title or 'VLC Playlist')}</title>",
                    "  <trackList>",
                ]
                for p in paths:
                    sp = str(p)
                    loc = sp if sp.startswith(("http://", "https://", "rtsp://")) else Path(sp).as_uri()
                    lines.append(f"    <track><location>{escape(loc)}</location><title>{escape(Path(sp).stem)}</title></track>")
                lines.extend(["  </trackList>", "</playlist>"])
                out.write_text("\n".join(lines), encoding="utf-8")
            else:
                lines = ["#EXTM3U"]
                for p in paths:
                    sp = str(p)
                    lines.append(f"#EXTINF:-1,{Path(sp).stem}")
                    lines.append(sp)
                out.write_text("\n".join(lines), encoding="utf-8")
            return True
        except Exception:
            return False

    # --- Bookmarks ---
    @Slot(str, result="QVariantList")
    def getBookmarks(self, media_path: str) -> list[dict[str, Any]]:
        if not media_path:
            return []
        norm = os.path.normpath(media_path) if not media_path.startswith(("http://", "https://", "rtsp://")) else media_path
        with self._lock, self._connect() as conn:
            rows = conn.execute(
                "SELECT * FROM bookmarks WHERE media_path = ? ORDER BY position_ms ASC",
                (norm,),
            ).fetchall()
        out = []
        for r in rows:
            d = dict(r)
            d["time_str"] = format_duration_ms(int(d["position_ms"]))
            out.append(d)
        return out

    @Slot(str, int, str)
    def addBookmark(self, media_path: str, position_ms: int, label: str = "") -> None:
        if not media_path:
            return
        norm = os.path.normpath(media_path) if not media_path.startswith(("http://", "https://", "rtsp://")) else media_path
        lbl = (label or "").strip() or f"Bookmark {format_duration_ms(position_ms)}"
        with self._lock, self._connect() as conn:
            conn.execute(
                "INSERT INTO bookmarks (media_path, position_ms, label, created_at) VALUES (?, ?, ?, ?)",
                (norm, max(0, position_ms), lbl, time.time()),
            )
            conn.commit()
        self.bookmarksChanged.emit()

    @Slot(int)
    def removeBookmark(self, bookmark_id: int) -> None:
        with self._lock, self._connect() as conn:
            conn.execute("DELETE FROM bookmarks WHERE id = ?", (bookmark_id,))
            conn.commit()
        self.bookmarksChanged.emit()

    # --- Network Streams ---
    @Slot(str, str, bool)
    def addNetworkStream(self, url: str, title: str = "", is_saved: bool = True) -> None:
        url = (url or "").strip()
        if not url:
            return
        proto = "SMB" if url.startswith(("\\\\", "smb://")) else (url.split("://")[0].upper() if "://" in url else "STREAM")
        lbl = (title or "").strip() or url.split("/")[-1] or url
        with self._lock, self._connect() as conn:
            existing = conn.execute("SELECT id, is_saved FROM network_streams WHERE url = ?", (url,)).fetchone()
            if existing:
                conn.execute(
                    "UPDATE network_streams SET title = ?, last_played_at = ?, is_saved = ? WHERE url = ?",
                    (lbl, time.time(), 1 if (is_saved or existing["is_saved"]) else 0, url),
                )
            else:
                conn.execute(
                    "INSERT INTO network_streams (url, title, protocol, last_played_at, is_saved) VALUES (?, ?, ?, ?, ?)",
                    (url, lbl, proto, time.time(), 1 if is_saved else 0),
                )
            conn.commit()
        self.networkStreamsChanged.emit()

    @Slot(int)
    def removeNetworkStream(self, stream_id: int) -> None:
        with self._lock, self._connect() as conn:
            conn.execute("DELETE FROM network_streams WHERE id = ?", (stream_id,))
            conn.commit()
        self.networkStreamsChanged.emit()

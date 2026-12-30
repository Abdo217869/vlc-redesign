from __future__ import annotations

import os
import string
from ctypes import windll
from pathlib import Path
from PySide6.QtCore import QObject, Slot
from PySide6.QtWidgets import QFileDialog


MEDIA_FILTER = (
    "Media & Playlists (*.mp4 *.mkv *.avi *.mov *.webm *.wmv *.flv *.m4v *.ts *.m2ts "
    "*.mp3 *.flac *.wav *.ogg *.opus *.aac *.m4a *.wma *.ac3 *.m3u *.m3u8 *.pls *.xspf *.cue);;"
    "Video Files (*.mp4 *.mkv *.avi *.mov *.webm *.wmv *.flv *.m4v *.ts);;"
    "Audio Files (*.mp3 *.flac *.wav *.ogg *.opus *.aac *.m4a);;"
    "Playlists (*.m3u *.m3u8 *.pls *.xspf *.cue);;"
    "All Files (*.*)"
)

SUBTITLE_FILTER = "Subtitle Files (*.srt *.vtt *.ass *.ssa *.sub);;All Files (*.*)"


class DialogHelper(QObject):
    """Native Windows file, folder, and save dialogs callable directly from QML."""

    @Slot(result="QVariantList")
    def pickMediaFiles(self) -> list[str]:
        files, _ = QFileDialog.getOpenFileNames(
            None,
            "Open Media Files",
            str(Path.home() / "Videos"),
            MEDIA_FILTER,
        )
        return [os.path.normpath(f) for f in files if f]

    @Slot(result=str)
    def pickMediaFile(self) -> str:
        path, _ = QFileDialog.getOpenFileName(
            None,
            "Open Media File",
            str(Path.home() / "Videos"),
            MEDIA_FILTER,
        )
        return os.path.normpath(path) if path else ""

    @Slot(result=str)
    def pickSubtitleFile(self) -> str:
        path, _ = QFileDialog.getOpenFileName(
            None,
            "Select Subtitle File",
            str(Path.home() / "Videos"),
            SUBTITLE_FILTER,
        )
        return os.path.normpath(path) if path else ""

    @Slot(str, result=str)
    def pickFolder(self, title: str = "Select Folder") -> str:
        folder = QFileDialog.getExistingDirectory(
            None,
            title or "Select Folder",
            str(Path.home()),
        )
        return os.path.normpath(folder) if folder else ""

    @Slot(str, result=str)
    def pickSavePlaylistFile(self, default_name: str = "playlist.m3u8") -> str:
        path, _ = QFileDialog.getSaveFileName(
            None,
            "Export Playlist",
            str(Path.home() / "Videos" / default_name),
            "M3U8 Playlist (*.m3u8);;XSPF Playlist (*.xspf)",
        )
        return os.path.normpath(path) if path else ""

    @Slot(str, str, result=str)
    def pickSaveConvertFile(self, default_name: str = "converted.mp4", ext: str = "mp4") -> str:
        path, _ = QFileDialog.getSaveFileName(
            None,
            "Save Converted Media",
            str(Path.home() / "Videos" / default_name),
            f"{ext.upper()} File (*.{ext});;All Files (*.*)",
        )
        return os.path.normpath(path) if path else ""

    @Slot(result=str)
    def pickSaveLogFile(self) -> str:
        path, _ = QFileDialog.getSaveFileName(
            None,
            "Save VLC Logs",
            str(Path.home() / "Desktop" / "vlc-redesign.log"),
            "Log Files (*.log *.txt)",
        )
        return os.path.normpath(path) if path else ""

    @Slot(result="QVariantList")
    def listOpticalDrives(self) -> list[str]:
        """Enumerate available Windows CD/DVD/Blu-ray drives (DRIVE_CDROM == 5)."""
        drives = []
        if os.name == "nt":
            try:
                bitmask = windll.kernel32.GetLogicalDrives()
                for idx, letter in enumerate(string.ascii_uppercase):
                    if bitmask & (1 << idx):
                        root = f"{letter}:\\"
                        if windll.kernel32.GetDriveTypeW(root) == 5:
                            drives.append(f"{letter}:")
            except Exception:
                pass
        return drives or ["D:"]

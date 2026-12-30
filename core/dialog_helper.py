from __future__ import annotations

import os
from pathlib import Path
from PySide6.QtCore import QObject, Slot
from PySide6.QtWidgets import QFileDialog


MEDIA_FILTER = (
    "Media Files (*.mp4 *.mkv *.avi *.mov *.webm *.wmv *.flv *.m4v *.ts *.m2ts "
    "*.mp3 *.flac *.wav *.ogg *.opus *.aac *.m4a *.wma *.ac3);;"
    "Video Files (*.mp4 *.mkv *.avi *.mov *.webm *.wmv *.flv *.m4v *.ts);;"
    "Audio Files (*.mp3 *.flac *.wav *.ogg *.opus *.aac *.m4a);;"
    "All Files (*.*)"
)

SUBTITLE_FILTER = "Subtitle Files (*.srt *.vtt *.ass *.ssa *.sub);;All Files (*.*)"


class DialogHelper(QObject):
    """Native Windows file & folder dialogs callable directly from QML."""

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

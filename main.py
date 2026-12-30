from __future__ import annotations

import os
import sys
from pathlib import Path

from PySide6.QtCore import Qt, QUrl
from PySide6.QtGui import QFont, QFontDatabase, QIcon
from PySide6.QtQml import QQmlApplicationEngine, qmlRegisterType
from PySide6.QtWidgets import QApplication

from core.dialog_helper import DialogHelper
from core.i18n import I18nManager
from core.library_manager import LibraryManager
from core.network_service import NetworkService
from core.settings_manager import SettingsManager
from core.subtitles_service import SubtitlesService
from core.thumbnail_provider import FramePreviewExtractor, SeekPreviewProvider
from core.video_renderer import VideoFrameBuffer, VlcVideoSurface
from core.vlc_engine import VlcEngine, vlc as vlc_module


def get_app_root() -> Path:
    if getattr(sys, "frozen", False) and hasattr(sys, "_MEIPASS"):
        return Path(sys._MEIPASS)
    return Path(__file__).resolve().parent


def get_data_dir() -> Path:
    base = os.environ.get("APPDATA")
    if base:
        return Path(base) / "VLC-Redesign"
    return Path.home() / ".vlc-redesign"


def main() -> int:
    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    QApplication.setHighDpiScaleFactorRoundingPolicy(
        Qt.HighDpiScaleFactorRoundingPolicy.PassThrough
    )

    app = QApplication(sys.argv)
    app.setApplicationName("VLC Media Player")
    app.setOrganizationName("VLC Redesign")
    app.setFont(QFont("Inter", 10))

    app_root = get_app_root()
    for _font in sorted((app_root / "assets" / "fonts").glob("Inter-*.otf")):
        QFontDatabase.addApplicationFont(str(_font))
    data_dir = get_data_dir()
    data_dir.mkdir(parents=True, exist_ok=True)

    icon_path = app_root / "assets" / "icons" / "vlc_cone.svg"
    if icon_path.exists():
        app.setWindowIcon(QIcon(str(icon_path)))

    # Core services
    settings_mgr = SettingsManager(data_dir)
    i18n_mgr = I18nManager(str(settings_mgr.get("language") or "en"))
    settings_mgr.languageRequested.connect(i18n_mgr.setLanguage)

    library_mgr = LibraryManager(data_dir)
    frame_buffer = VideoFrameBuffer()
    VlcVideoSurface.set_shared_buffer(frame_buffer)

    preview_provider = SeekPreviewProvider(data_dir / "previews")
    preview_extractor = FramePreviewExtractor(vlc_module, preview_provider, data_dir / "thumbs")
    vlc_engine = VlcEngine(settings_mgr, library_mgr, frame_buffer, preview_extractor)
    subtitles_svc = SubtitlesService(data_dir)
    network_svc = NetworkService()
    dialog_helper = DialogHelper()

    # Keep strong Python references for the entire Qt application lifetime
    app._services = [
        settings_mgr, i18n_mgr, library_mgr, frame_buffer,
        preview_provider, preview_extractor, vlc_engine,
        subtitles_svc, network_svc, dialog_helper,
    ]

    # Register custom Scene Graph video item
    qmlRegisterType(VlcVideoSurface, "VLCPlayer", 1, 0, "VlcVideoSurface")

    engine = QQmlApplicationEngine()
    engine.addImageProvider("preview", preview_provider)

    ctx = engine.rootContext()
    ctx.setContextProperty("settingsMgr", settings_mgr)
    ctx.setContextProperty("i18n", i18n_mgr)
    ctx.setContextProperty("libraryMgr", library_mgr)
    ctx.setContextProperty("vlcEngine", vlc_engine)
    ctx.setContextProperty("previewExtractor", preview_extractor)
    ctx.setContextProperty("subtitlesSvc", subtitles_svc)
    ctx.setContextProperty("networkSvc", network_svc)
    ctx.setContextProperty("dialogHelper", dialog_helper)

    qml_file = app_root / "qml" / "main.qml"
    engine.load(QUrl.fromLocalFile(str(qml_file)))

    if not engine.rootObjects():
        sys.stderr.write("Failed to load QML root window.\n")
        return 1

    # Open media passed via CLI (e.g. Open With / drag onto exe)
    if len(sys.argv) > 1:
        arg_paths = [a for a in sys.argv[1:] if a and not a.startswith("-")]
        if len(arg_paths) == 1:
            vlc_engine.openMedia(arg_paths[0])
        elif len(arg_paths) > 1:
            vlc_engine.playList(arg_paths, 0)

    app.aboutToQuit.connect(vlc_engine.shutdown)
    return app.exec()


if __name__ == "__main__":
    raise SystemExit(main())

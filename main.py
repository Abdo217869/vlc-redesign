from __future__ import annotations

import json
import os
import sys
from pathlib import Path

from PySide6.QtCore import Qt, QUrl
from PySide6.QtGui import QFont, QFontDatabase, QIcon
from PySide6.QtNetwork import QLocalServer, QLocalSocket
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
from core.win_integration import WindowsIntegration


IPC_SERVER_NAME = "vlc-redesign-single-instance-v1"


def get_app_root() -> Path:
    if getattr(sys, "frozen", False) and hasattr(sys, "_MEIPASS"):
        return Path(sys._MEIPASS)
    return Path(__file__).resolve().parent


def get_data_dir() -> Path:
    base = os.environ.get("APPDATA")
    if base:
        return Path(base) / "VLC-Redesign"
    return Path.home() / ".vlc-redesign"


def _try_forward_to_running_instance(arg_paths: list[str]) -> bool:
    sock = QLocalSocket()
    sock.connectToServer(IPC_SERVER_NAME)
    if not sock.waitForConnected(250):
        return False
    payload = json.dumps({"paths": arg_paths}, ensure_ascii=False).encode("utf-8")
    sock.write(payload)
    sock.flush()
    sock.waitForBytesWritten(500)
    sock.disconnectFromServer()
    return True


def main() -> int:
    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    QApplication.setHighDpiScaleFactorRoundingPolicy(
        Qt.HighDpiScaleFactorRoundingPolicy.PassThrough
    )

    app = QApplication(sys.argv)
    app.setApplicationName("VLC Media Player")
    app.setOrganizationName("VLC Redesign")

    app_root = get_app_root()
    for _font in sorted((app_root / "assets" / "fonts").glob("Inter-*.otf")):
        QFontDatabase.addApplicationFont(str(_font))
    app.setFont(QFont("Inter", 10))

    data_dir = get_data_dir()
    data_dir.mkdir(parents=True, exist_ok=True)

    icon_path = app_root / "assets" / "icons" / "vlc_cone.svg"
    if icon_path.exists():
        app.setWindowIcon(QIcon(str(icon_path)))

    # Core services
    settings_mgr = SettingsManager(data_dir)
    arg_paths = [a for a in sys.argv[1:] if a and not a.startswith("-")]

    # Single-instance enforcement via QLocalServer / QLocalSocket
    local_server: QLocalServer | None = None
    if settings_mgr.get("single_instance") is not False:
        if _try_forward_to_running_instance(arg_paths):
            return 0
        QLocalServer.removeServer(IPC_SERVER_NAME)
        local_server = QLocalServer(app)
        local_server.listen(IPC_SERVER_NAME)

    i18n_mgr = I18nManager(str(settings_mgr.get("language") or "en"))
    settings_mgr.languageRequested.connect(i18n_mgr.setLanguage)

    library_mgr = LibraryManager(data_dir)
    frame_buffer = VideoFrameBuffer()
    VlcVideoSurface.set_shared_buffer(frame_buffer)

    preview_provider = SeekPreviewProvider(data_dir / "previews")
    preview_extractor = FramePreviewExtractor(vlc_module, preview_provider, data_dir / "thumbs")
    library_mgr.set_thumbnail_callback(preview_extractor.queue_library_thumbnail)
    preview_extractor.thumbnailSaved.connect(library_mgr.saveThumbForMedia)
    vlc_engine = VlcEngine(settings_mgr, library_mgr, frame_buffer, preview_extractor, i18n=i18n_mgr)
    subtitles_svc = SubtitlesService(data_dir)
    network_svc = NetworkService()
    dialog_helper = DialogHelper()
    win_integration = WindowsIntegration(app)
    app.installNativeEventFilter(win_integration.event_filter)

    # Keep strong Python references for the entire Qt application lifetime
    app._services = [
        settings_mgr, i18n_mgr, library_mgr, frame_buffer,
        preview_provider, preview_extractor, vlc_engine,
        subtitles_svc, network_svc, dialog_helper, local_server, win_integration,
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

    root_win = engine.rootObjects()[0]

    # Attach Windows Taskbar progress & hardware media keys
    try:
        win_integration.attach_window(int(root_win.winId()))
        def _sync_taskbar() -> None:
            win_integration.update_taskbar_progress(
                vlc_engine.positionMs, vlc_engine.durationMs, vlc_engine.isPlaying, vlc_engine.hasMedia
            )
        vlc_engine.timeChanged.connect(_sync_taskbar)
        vlc_engine.stateChanged.connect(_sync_taskbar)
        def _on_media_key(act: str) -> None:
            if act == "play_pause": vlc_engine.togglePlayPause()
            elif act == "stop": vlc_engine.stop()
            elif act == "next": vlc_engine.nextTrack()
            elif act == "prev": vlc_engine.previousTrack()
        win_integration.mediaKeyPressed.connect(_on_media_key)
    except Exception:
        pass

    # Handle incoming files from secondary instances
    if local_server is not None:
        def _on_new_ipc_connection() -> None:
            while local_server.hasPendingConnections():
                conn = local_server.nextPendingConnection()
                if conn is None:
                    continue
                if conn.waitForReadyRead(500):
                    raw = bytes(conn.readAll()).decode("utf-8", errors="ignore")
                    try:
                        data = json.loads(raw)
                        paths = data.get("paths") or []
                        if len(paths) == 1:
                            vlc_engine.openMedia(paths[0])
                        elif len(paths) > 1:
                            vlc_engine.playList(paths, 0)
                        root_win.showNormal()
                        root_win.raise_()
                        root_win.requestActivate()
                    except Exception:
                        pass
                conn.deleteLater()

        local_server.newConnection.connect(_on_new_ipc_connection)

    # Open media passed via CLI (e.g. Open With / drag onto exe)
    if len(arg_paths) == 1:
        vlc_engine.openMedia(arg_paths[0])
    elif len(arg_paths) > 1:
        vlc_engine.playList(arg_paths, 0)

    app.aboutToQuit.connect(vlc_engine.shutdown)
    return app.exec()


if __name__ == "__main__":
    raise SystemExit(main())

from __future__ import annotations

import os
import shutil
import sys
import tempfile
import traceback
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from PySide6.QtCore import QTimer, QUrl
from PySide6.QtGui import QFont
from PySide6.QtQml import QQmlApplicationEngine, qmlRegisterType
from PySide6.QtWidgets import QApplication

from core.dialog_helper import DialogHelper
from core.i18n import I18nManager
from core.library_manager import LibraryManager, VIDEO_EXTS
from core.network_service import NetworkService
from core.settings_manager import SettingsManager
from core.subtitles_service import SubtitlesService
from core.thumbnail_provider import FramePreviewExtractor, SeekPreviewProvider
from core.video_renderer import VideoFrameBuffer, VlcVideoSurface
from core.vlc_engine import VlcEngine, vlc as vlc_module


def _find_sample_video() -> Path | None:
    vdir = Path.home() / "Videos"
    if not vdir.is_dir():
        return None
    for p in vdir.rglob("*"):
        if p.is_file() and p.suffix.lower() in VIDEO_EXTS and p.stat().st_size > 100_000:
            return p
    return None


def main() -> int:
    os.environ["QT_QUICK_CONTROLS_STYLE"] = "Basic"
    app = QApplication(sys.argv)
    app.setFont(QFont("Inter", 10))

    tmp_dir = Path(tempfile.mkdtemp(prefix="vlc_smoke_"))
    data_dir = tmp_dir / "data"
    data_dir.mkdir(parents=True, exist_ok=True)

    errors: list[str] = []
    warnings: list[str] = []

    def _excepthook(exc_type, exc_val, exc_tb):
        errors.append("".join(traceback.format_exception(exc_type, exc_val, exc_tb)))

    sys.excepthook = _excepthook

    settings_mgr = SettingsManager(data_dir)
    settings_mgr.set("onboarding_completed", True)
    settings_mgr.set("auto_scan_startup", False)
    i18n_mgr = I18nManager("en")
    settings_mgr.languageRequested.connect(i18n_mgr.setLanguage)

    library_mgr = LibraryManager(data_dir)
    frame_buffer = VideoFrameBuffer()
    VlcVideoSurface.set_shared_buffer(frame_buffer)

    preview_provider = SeekPreviewProvider(data_dir / "previews")
    preview_extractor = FramePreviewExtractor(vlc_module, preview_provider, data_dir / "thumbs")
    vlc_engine = VlcEngine(settings_mgr, library_mgr, frame_buffer, preview_extractor, i18n=i18n_mgr)
    subtitles_svc = SubtitlesService(data_dir)
    network_svc = NetworkService()
    dialog_helper = DialogHelper()

    app._services = [
        settings_mgr, i18n_mgr, library_mgr, frame_buffer,
        preview_provider, preview_extractor, vlc_engine,
        subtitles_svc, network_svc, dialog_helper,
    ]

    qmlRegisterType(VlcVideoSurface, "VLCPlayer", 1, 0, "VlcVideoSurface")

    engine = QQmlApplicationEngine()
    engine.warnings.connect(lambda ws: warnings.extend(str(w.toString()) for w in ws))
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

    engine.load(QUrl.fromLocalFile(str(ROOT / "qml" / "main.qml")))
    roots = engine.rootObjects()
    if not roots:
        print("FAIL: No QML root objects loaded", file=sys.stderr)
        return 1
    win = roots[0]

    sample = _find_sample_video()
    arabic_copy: Path | None = None
    if sample is not None:
        try:
            arabic_copy = tmp_dir / f"فيديو تجريبي مع مسافات{sample.suffix}"
            os.link(sample, arabic_copy)
        except Exception:
            try:
                if sample.stat().st_size < 30_000_000:
                    shutil.copy2(sample, arabic_copy)
                else:
                    arabic_copy = None
            except Exception:
                arabic_copy = None

    def fail_if_needed(cond: bool, msg: str) -> None:
        if not cond:
            errors.append(f"ASSERTION FAILED: {msg}")

    def find_child_prop(name: str):
        return win.findChild(object, name)

    def step_video_start() -> None:
        try:
            if sample is not None:
                vlc_engine.setVolume(2)
                vlc_engine.openMedia(str(sample))
                QTimer.singleShot(2100, step_video_check)
            else:
                step_tabs_and_modals()
        except Exception:
            errors.append(traceback.format_exc())
            finish()

    def step_video_check() -> None:
        try:
            fail_if_needed(vlc_engine.isPlaying, f"Expected isPlaying=True for {sample}")
            w, h = frame_buffer.resolution
            fail_if_needed(w > 0 and h > 0, f"Expected decoded video resolution > 0, got {(w, h)}")
            if arabic_copy is not None and arabic_copy.exists():
                uri = arabic_copy.as_uri()
                vlc_engine.openMedia(uri)
                QTimer.singleShot(1400, step_arabic_check)
            else:
                step_tabs_and_modals()
        except Exception:
            errors.append(traceback.format_exc())
            finish()

    def step_arabic_check() -> None:
        try:
            fail_if_needed(
                vlc_engine.currentPath == os.path.normpath(str(arabic_copy)),
                f"Arabic file:/// URI decode mismatch: {vlc_engine.currentPath} != {arabic_copy}",
            )
            fail_if_needed(vlc_engine.isPlaying, "Expected Arabic filename with spaces to play")
            step_tabs_and_modals()
        except Exception:
            errors.append(traceback.format_exc())
            finish()

    def step_tabs_and_modals() -> None:
        try:
            for tab in ("player", "home", "videos", "music", "network", "playlists", "recents", "player"):
                win.setProperty("activeTab", tab)
                app.processEvents()

            # Language & theme toggles
            for lang in ("ar", "en"):
                settings_mgr.set("language", lang)
                app.processEvents()
            for th in ("light", "system", "dark"):
                settings_mgr.set("theme_mode", th)
                app.processEvents()

            # Open/close modals & settings tabs via objectName or QML properties
            for obj_name in (
                "onboardingModal", "profilesModal", "newPlaylistModal",
                "openNetworkModal", "shortcutsModal", "addSubtitlesModal",
                "customizeOverlay", "equalizerPopup", "queueDrawer",
                "jumpTimeModal", "openDiscModal", "openCaptureModal",
                "videoEffectsModal", "mediaInfoModal", "convertStreamModal",
                "messagesLogModal",
            ):
                item = win.findChild(object, obj_name)
                if item is not None:
                    item.setProperty("open", True)
                    app.processEvents()
                    item.setProperty("open", False)
                    app.processEvents()

            settings_modal = win.findChild(object, "settingsModal")
            if settings_modal is not None:
                settings_modal.setProperty("open", True)
                for stab in (
                    "general", "interface", "privacy", "controls",
                    "playback", "video", "audio", "subtitles", "library",
                    "network", "performance", "recording", "extensions", "about",
                ):
                    settings_modal.setProperty("activeTab", stab)
                    app.processEvents()
                settings_modal.setProperty("open", False)
                app.processEvents()
            else:
                # Fallback via shortcut action
                win.executeShortcutAction("settings")
                app.processEvents()
                win.executeShortcutAction("settings")
                app.processEvents()

            finish()
        except Exception:
            errors.append(traceback.format_exc())
            finish()

    def finish() -> None:
        try:
            vlc_engine.shutdown()
        except Exception:
            errors.append(traceback.format_exc())
        app.quit()

    QTimer.singleShot(350, step_video_start)
    app.exec()

    shutil.rmtree(tmp_dir, ignore_errors=True)

    if warnings:
        print(f"FAIL: {len(warnings)} QML warnings:", file=sys.stderr)
        for w in warnings:
            print("  WARN:", w, file=sys.stderr)
    if errors:
        print(f"FAIL: {len(errors)} errors:", file=sys.stderr)
        for e in errors:
            print("  ERR:", e, file=sys.stderr)

    if warnings or errors:
        return 1

    print("SMOKE OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

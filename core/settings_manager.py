from __future__ import annotations

import copy
import json
import os
try:
    import winreg
except ImportError:  # non-Windows
    winreg = None  # type: ignore
from pathlib import Path
from typing import Any

from PySide6.QtCore import QObject, Property, Signal, Slot


ACCENT_PALETTE = [
    {"id": "orange", "name_en": "Orange", "name_ar": "برتقالي", "hex": "#FF8800"},
    {"id": "red", "name_en": "Red", "name_ar": "أحمر", "hex": "#E53935"},
    {"id": "yellow", "name_en": "Yellow", "name_ar": "أصفر", "hex": "#F5B800"},
    {"id": "green", "name_en": "Green", "name_ar": "أخضر", "hex": "#34C759"},
    {"id": "cyan", "name_en": "Cyan", "name_ar": "سماوي", "hex": "#32ADE6"},
    {"id": "blue", "name_en": "Blue", "name_ar": "أزرق", "hex": "#0A84FF"},
    {"id": "purple", "name_en": "Purple", "name_ar": "بنفسجي", "hex": "#AF52DE"},
    {"id": "pink", "name_en": "Pink", "name_ar": "وردي", "hex": "#FF2D55"},
    {"id": "gray", "name_en": "Gray", "name_ar": "رمادي", "hex": "#8E8E93"},
]

TOOLBAR_PRESETS = {
    "standard": [
        "queue", "subtitles", "audio", "speed", "chapters",
        "ab_loop", "snapshot", "settings", "fullscreen",
    ],
    "minimal": [
        "queue", "subtitles", "audio", "settings", "fullscreen",
    ],
    "pro": [
        "queue", "subtitles", "audio", "speed", "chapters", "bookmarks",
        "ab_loop", "sleep_timer", "snapshot", "record", "mini_player",
        "settings", "fullscreen",
    ],
}

ALL_TOOLBAR_BUTTONS = [
    "queue", "subtitles", "audio", "video_effects", "speed", "chapters", "bookmarks",
    "ab_loop", "sleep_timer", "snapshot", "record", "mini_player",
    "shuffle", "repeat", "media_info", "cast", "settings", "fullscreen",
]

DEFAULT_SHORTCUTS = {
    "play_pause": {"key": "Space", "label_en": "Play / Pause", "label_ar": "تشغيل / إيقاف مؤقت", "category": "Playback"},
    "stop": {"key": "S", "label_en": "Stop Playback", "label_ar": "إيقاف التشغيل", "category": "Playback"},
    "next_frame": {"key": "E", "label_en": "Next Frame", "label_ar": "الإطار التالي", "category": "Playback"},
    "fullscreen": {"key": "F", "label_en": "Toggle Fullscreen", "label_ar": "تبديل ملء الشاشة", "category": "Window"},
    "mute": {"key": "M", "label_en": "Mute / Unmute", "label_ar": "كتم / إلغاء الكتم", "category": "Audio"},
    "vol_up": {"key": "Up", "label_en": "Volume Up", "label_ar": "رفع الصوت", "category": "Audio"},
    "vol_down": {"key": "Down", "label_en": "Volume Down", "label_ar": "خفض الصوت", "category": "Audio"},
    "vol_up_ctrl": {"key": "Ctrl+Up", "label_en": "Volume Up (VLC)", "label_ar": "رفع الصوت (VLC)", "category": "Audio"},
    "vol_down_ctrl": {"key": "Ctrl+Down", "label_en": "Volume Down (VLC)", "label_ar": "خفض الصوت (VLC)", "category": "Audio"},
    "seek_back": {"key": "Left", "label_en": "Skip Backward", "label_ar": "رجوع سريع", "category": "Navigation"},
    "seek_forward": {"key": "Right", "label_en": "Skip Forward", "label_ar": "تقديم سريع", "category": "Navigation"},
    "jump_short_back": {"key": "Shift+Left", "label_en": "Jump Back 3s", "label_ar": "رجوع 3 ثوانٍ", "category": "Navigation"},
    "jump_short_fwd": {"key": "Shift+Right", "label_en": "Jump Forward 3s", "label_ar": "تقديم 3 ثوانٍ", "category": "Navigation"},
    "jump_med_back": {"key": "Alt+Left", "label_en": "Jump Back 10s", "label_ar": "رجوع 10 ثوانٍ", "category": "Navigation"},
    "jump_med_fwd": {"key": "Alt+Right", "label_en": "Jump Forward 10s", "label_ar": "تقديم 10 ثوانٍ", "category": "Navigation"},
    "jump_long_back": {"key": "Ctrl+Left", "label_en": "Jump Back 1 min", "label_ar": "رجوع دقيقة", "category": "Navigation"},
    "jump_long_fwd": {"key": "Ctrl+Right", "label_en": "Jump Forward 1 min", "label_ar": "تقديم دقيقة", "category": "Navigation"},
    "jump_time": {"key": "Ctrl+T", "label_en": "Jump to Time", "label_ar": "القفز لوقت محدد", "category": "Navigation"},
    "show_time": {"key": "T", "label_en": "Show Position OSD", "label_ar": "إظهار الوقت الحالي", "category": "Navigation"},
    "next_track": {"key": "N", "label_en": "Next Media", "label_ar": "الملف التالي", "category": "Playback"},
    "prev_track": {"key": "P", "label_en": "Previous Media", "label_ar": "الملف السابق", "category": "Playback"},
    "speed_up": {"key": "]", "label_en": "Speed Up (+0.25x)", "label_ar": "زيادة السرعة (+0.25x)", "category": "Playback"},
    "speed_down": {"key": "[", "label_en": "Slow Down (-0.25x)", "label_ar": "إبطاء السرعة (-0.25x)", "category": "Playback"},
    "speed_fine_up": {"key": "+", "label_en": "Fine Speed Up (+0.1x)", "label_ar": "زيادة سرعة دقيقة (+0.1x)", "category": "Playback"},
    "speed_fine_down": {"key": "-", "label_en": "Fine Slow Down (-0.1x)", "label_ar": "إبطاء دقيق (-0.1x)", "category": "Playback"},
    "speed_reset": {"key": "=", "label_en": "Reset Speed (1.0x)", "label_ar": "إرجاع السرعة 1x", "category": "Playback"},
    "subtitles_cycle": {"key": "V", "label_en": "Next Subtitle Track", "label_ar": "مسار الترجمة التالي", "category": "Subtitles"},
    "subtitles_prev": {"key": "Shift+V", "label_en": "Previous Subtitle Track", "label_ar": "مسار الترجمة السابق", "category": "Subtitles"},
    "audio_cycle": {"key": "B", "label_en": "Cycle Audio Track", "label_ar": "تبديل مسار الصوت", "category": "Audio"},
    "aspect_cycle": {"key": "A", "label_en": "Cycle Aspect Ratio", "label_ar": "تبديل نسبة الأبعاد", "category": "Video"},
    "crop_cycle": {"key": "C", "label_en": "Cycle Video Crop", "label_ar": "تبديل قص الفيديو", "category": "Video"},
    "zoom_cycle": {"key": "Z", "label_en": "Cycle Video Zoom", "label_ar": "تبديل تكبير الفيديو", "category": "Video"},
    "deinterlace_cycle": {"key": "D", "label_en": "Cycle Deinterlace", "label_ar": "تبديل إزالة التشابك", "category": "Video"},
    "audio_delay_down": {"key": "J", "label_en": "Audio Delay -50ms", "label_ar": "تقديم الصوت -50ms", "category": "Sync"},
    "audio_delay_up": {"key": "K", "label_en": "Audio Delay +50ms", "label_ar": "تأخير الصوت +50ms", "category": "Sync"},
    "sub_delay_down": {"key": "G", "label_en": "Subtitle Delay -50ms", "label_ar": "تقديم الترجمة -50ms", "category": "Sync"},
    "sub_delay_up": {"key": "H", "label_en": "Subtitle Delay +50ms", "label_ar": "تأخير الترجمة +50ms", "category": "Sync"},
    "snapshot": {"key": "Shift+S", "label_en": "Take Snapshot", "label_ar": "التقاط صورة", "category": "Video"},
    "record": {"key": "Shift+R", "label_en": "Record Clip", "label_ar": "تسجيل مقطع", "category": "Video"},
    "ab_loop": {"key": "L", "label_en": "A-B Loop Toggle", "label_ar": "تبديل تكرار A-B", "category": "Playback"},
    "add_bookmark": {"key": "Ctrl+B", "label_en": "Add Bookmark", "label_ar": "إضافة علامة مرجعية", "category": "Navigation"},
    "open_file": {"key": "Ctrl+O", "label_en": "Open Media File", "label_ar": "فتح ملف وسائط", "category": "General"},
    "open_network": {"key": "Ctrl+N", "label_en": "Open Network Stream", "label_ar": "فتح بث شبكي", "category": "General"},
    "open_disc": {"key": "Ctrl+D", "label_en": "Open Disc", "label_ar": "فتح قرص", "category": "General"},
    "open_capture": {"key": "Ctrl+Shift+C", "label_en": "Open Capture Device", "label_ar": "فتح جهاز التقاط", "category": "General"},
    "media_info": {"key": "Ctrl+I", "label_en": "Media Information", "label_ar": "معلومات الوسائط", "category": "General"},
    "settings": {"key": "Ctrl+,", "label_en": "Open Settings", "label_ar": "فتح الإعدادات", "category": "General"},
    "hide_ui": {"key": "Ctrl+H", "label_en": "Toggle Minimal Interface", "label_ar": "إخفاء / إظهار الواجهة", "category": "Window"},
    "mini_player": {"key": "Ctrl+M", "label_en": "Toggle Mini Player", "label_ar": "تبديل المشغل المصغر", "category": "Window"},
    "messages_logs": {"key": "Ctrl+Shift+M", "label_en": "Messages & Logs", "label_ar": "سجل الرسائل", "category": "General"},
    "queue_toggle": {"key": "Ctrl+L", "label_en": "Toggle Play Queue", "label_ar": "إظهار قائمة الانتظار", "category": "Window"},
}


def _default_media_folders() -> list[str]:
    home = Path.home()
    candidates = [home / "Videos", home / "Music"]
    return [str(p) for p in candidates if p.exists()]


INSTANCE_LEVEL_KEYS = {
    "sub_font_size", "sub_color", "sub_bg_opacity", "sub_autoload",
    "sub_preferred_lang", "audio_preferred_lang", "sub_encoding", "sub_margin",
    "audio_output", "normalize_audio", "audio_time_stretch",
    "audio_compressor", "audio_spatializer",
    "http_proxy", "hw_decode", "decode_threads",
    "file_caching_ms", "network_caching_ms",
    "video_transform", "video_sharpen",
}


def _default_profile_settings() -> dict[str, Any]:
    home = Path.home()
    return {
        # General
        "language": "en",
        "startup_view": "player",  # player | home | videos | music
        "single_instance": True,
        "onboarding_completed": False,
        "always_on_top": False,
        "window_x": -1,
        "window_y": -1,
        "window_w": 1366,
        "window_h": 820,

        # Interface
        "theme_mode": "dark",  # dark | light | system
        "accent_color": "#FF8800",
        "accent_id": "orange",
        "ui_scale": 1.0,
        "glass_blur": True,
        "autohide_seconds": 3,
        "show_audio_meter": True,
        "show_seek_preview": True,
        "show_sub_timeline": True,

        # Privacy
        "save_history": True,
        "remember_position": True,
        "fetch_online_metadata": True,

        # Controls
        "seek_step_seconds": 10,
        "mouse_wheel_action": "volume",  # volume | seek
        "double_click_fullscreen": True,
        "toolbar_buttons": list(TOOLBAR_PRESETS["minimal"]),
        "shortcuts": copy.deepcopy(DEFAULT_SHORTCUTS),

        # Playback
        "default_speed": 1.0,
        "auto_play_next": True,
        "pause_when_minimized": False,
        "resume_behavior": "always",  # always | ask | never

        # Video
        "default_aspect_ratio": "Default",
        "deinterlace_mode": "auto",  # off | auto | on
        "deinterlace_filter": "yadif",  # yadif | blend | bob | linear | x
        "video_brightness": 1.0,
        "video_contrast": 1.0,
        "video_saturation": 1.0,
        "video_hue": 0.0,
        "video_gamma": 1.0,
        "video_crop": "Default",
        "video_scale": 0.0,
        "video_transform": "none",  # none | 90 | 180 | 270 | hflip | vflip
        "video_sharpen": False,
        "snapshot_folder": str(home / "Pictures" / "VLC Snapshots"),
        "snapshot_format": "png",

        # Audio
        "allow_volume_boost": True,
        "audio_output": "auto",
        "audio_device_id": "",
        "audio_channel_mode": "stereo",  # stereo | mono | left | right | reverse
        "audio_preferred_lang": "en",
        "audio_time_stretch": True,
        "audio_compressor": False,
        "audio_spatializer": False,
        "normalize_audio": False,
        "eq_enabled": False,
        "eq_preset": "Flat",
        "eq_preamp": 0.0,
        "eq_bands": [0.0] * 10,
        "volume": 85,

        # Subtitles
        "sub_autoload": True,
        "sub_font_size": 24,
        "sub_color": "#FFFFFF",
        "sub_bg_opacity": 0.55,
        "sub_preferred_lang": "en",
        "sub_encoding": "auto",
        "sub_margin": 0,
        "opensubtitles_api_key": "",

        # Library
        "watched_folders": _default_media_folders(),
        "auto_scan_startup": True,

        # Network
        "network_caching_ms": 1000,
        "http_proxy": "",
        "dlna_enabled": True,
        "smb_enabled": True,

        # Performance
        "hw_decode": True,
        "decode_threads": 0,
        "file_caching_ms": 300,

        # Recording
        "record_folder": str(home / "Videos" / "VLC Recordings"),
        "record_format": "mp4",
        "show_rec_indicator": True,

        # Extensions
        "extensions": {
            "opensubtitles": True,
            "dlna": True,
            "smb": True,
            "visualizer": True,
            "auto_resume": True,
        },
    }


def detect_windows_dark_mode() -> bool:
    if winreg is None:
        return True
    try:
        key = winreg.OpenKey(
            winreg.HKEY_CURRENT_USER,
            r"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize",
        )
        value, _ = winreg.QueryValueEx(key, "AppsUseLightTheme")
        winreg.CloseKey(key)
        return value == 0
    except Exception:
        return True


class SettingsManager(QObject):
    settingsChanged = Signal()
    themeChanged = Signal()
    accentChanged = Signal()
    toolbarChanged = Signal()
    shortcutsChanged = Signal()
    profilesChanged = Signal()
    languageRequested = Signal(str)
    instanceOptionChanged = Signal(str)

    def __init__(self, data_dir: Path, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._data_dir = data_dir
        self._data_dir.mkdir(parents=True, exist_ok=True)
        self._file = self._data_dir / "settings.json"
        self._store: dict[str, Any] = {}
        self._load()

    def _load(self) -> None:
        if self._file.exists():
            try:
                self._store = json.loads(self._file.read_text(encoding="utf-8"))
            except Exception:
                self._store = {}
        if "profiles" not in self._store or not self._store["profiles"]:
            self._store = {
                "active_profile": "default",
                "profiles": {
                    "default": {
                        "id": "default",
                        "name": "Default",
                        "avatar_color": "#FF8800",
                        "settings": _default_profile_settings(),
                    }
                },
            }
        # Merge missing keys for forward compatibility
        defaults = _default_profile_settings()
        for prof in self._store["profiles"].values():
            s = prof.setdefault("settings", {})
            for k, v in defaults.items():
                if k not in s:
                    s[k] = copy.deepcopy(v)
            # Ensure all shortcuts exist
            sc = s.setdefault("shortcuts", {})
            for sk, sv in DEFAULT_SHORTCUTS.items():
                if sk not in sc:
                    sc[sk] = copy.deepcopy(sv)
            ext = s.setdefault("extensions", {})
            for ek, ev in defaults["extensions"].items():
                if ek not in ext:
                    ext[ek] = ev
        if self._store.get("active_profile") not in self._store["profiles"]:
            self._store["active_profile"] = next(iter(self._store["profiles"]))
        self._save()

    def _save(self) -> None:
        try:
            self._file.write_text(
                json.dumps(self._store, indent=2, ensure_ascii=False),
                encoding="utf-8",
            )
        except Exception:
            pass

    @property
    def _active(self) -> dict[str, Any]:
        pid = self._store["active_profile"]
        return self._store["profiles"][pid]["settings"]

    @Property("QVariantMap", notify=settingsChanged)
    def values(self) -> dict[str, Any]:
        v = dict(self._active)
        v["opensubtitles_api_key"] = self._secret_get()
        return v

    @Property("QVariantList", constant=True)
    def accentPalette(self) -> list[dict[str, str]]:
        return ACCENT_PALETTE

    @Property("QVariantList", constant=True)
    def allToolbarButtons(self) -> list[str]:
        return ALL_TOOLBAR_BUTTONS

    @Property("QVariantList", notify=toolbarChanged)
    def toolbarButtons(self) -> list[str]:
        return list(self._active.get("toolbar_buttons", TOOLBAR_PRESETS["standard"]))

    @Property(str, notify=themeChanged)
    def themeMode(self) -> str:
        return self._active.get("theme_mode", "dark")

    @Property(bool, notify=themeChanged)
    def isDark(self) -> bool:
        mode = self.themeMode
        if mode == "dark":
            return True
        if mode == "light":
            return False
        return detect_windows_dark_mode()

    @Property(str, notify=accentChanged)
    def accentColor(self) -> str:
        return self._active.get("accent_color", "#FF8800")

    @Property(str, notify=accentChanged)
    def accentId(self) -> str:
        return self._active.get("accent_id", "orange")

    @Property(str, notify=profilesChanged)
    def activeProfileId(self) -> str:
        return self._store["active_profile"]

    @Property(str, notify=profilesChanged)
    def activeProfileName(self) -> str:
        pid = self._store["active_profile"]
        return self._store["profiles"][pid]["name"]

    @Property("QVariantList", notify=profilesChanged)
    def profiles(self) -> list[dict[str, Any]]:
        out = []
        active_id = self._store["active_profile"]
        for pid, pdata in self._store["profiles"].items():
            out.append({
                "id": pid,
                "name": pdata["name"],
                "avatar_color": pdata.get("avatar_color", "#FF8800"),
                "accent_color": pdata["settings"].get("accent_color", "#FF8800"),
                "theme_mode": pdata["settings"].get("theme_mode", "dark"),
                "language": pdata["settings"].get("language", "en"),
                "is_active": pid == active_id,
            })
        return out

    @Property("QVariantList", notify=shortcutsChanged)
    def shortcutsList(self) -> list[dict[str, Any]]:
        sc = self._active.get("shortcuts", DEFAULT_SHORTCUTS)
        return [
            {
                "action": action,
                "key": data["key"],
                "label_en": data["label_en"],
                "label_ar": data["label_ar"],
                "category": data["category"],
            }
            for action, data in sc.items()
        ]

    @Slot(str, result="QVariant")
    def get(self, key: str) -> Any:
        if key == "opensubtitles_api_key":
            return self._secret_get()
        return self._active.get(key)

    def _secret_get(self) -> str:
        try:
            import keyring
            v = keyring.get_password("vlc-redesign", "opensubtitles_api_key")
            if v:
                return v
        except Exception:
            pass
        return str(self._active.get("opensubtitles_api_key", "") or "")

    def _secret_set(self, value: str) -> None:
        try:
            import keyring
            if value:
                keyring.set_password("vlc-redesign", "opensubtitles_api_key", value)
            else:
                try:
                    keyring.delete_password("vlc-redesign", "opensubtitles_api_key")
                except Exception:
                    pass
            self._active["opensubtitles_api_key"] = ""
            return
        except Exception:
            pass
        self._active["opensubtitles_api_key"] = value

    @Slot(str, "QVariant")
    def set(self, key: str, value: Any) -> None:
        if hasattr(value, "toVariant"):
            value = value.toVariant()
        if key == "opensubtitles_api_key":
            self._secret_set(str(value or ""))
        else:
            self._active[key] = value
            # Keep extension toggles synchronized
            ext_sync = {"dlna_enabled": "dlna", "smb_enabled": "smb", "remember_position": "auto_resume"}
            if key in ext_sync:
                self._active.setdefault("extensions", {})[ext_sync[key]] = bool(value)
        self._save()
        self.settingsChanged.emit()
        if key == "theme_mode":
            self.themeChanged.emit()
        elif key in ("accent_color", "accent_id"):
            self.accentChanged.emit()
        elif key == "toolbar_buttons":
            self.toolbarChanged.emit()
        elif key == "language":
            self.languageRequested.emit(str(value))
        elif key in INSTANCE_LEVEL_KEYS:
            self.instanceOptionChanged.emit(key)

    @Slot(str, str)
    def setAccent(self, accent_id: str, hex_color: str) -> None:
        self._active["accent_id"] = accent_id
        self._active["accent_color"] = hex_color
        self._store["profiles"][self._store["active_profile"]]["avatar_color"] = hex_color
        self._save()
        self.accentChanged.emit()
        self.settingsChanged.emit()
        self.profilesChanged.emit()

    @Slot(str, bool)
    def setExtensionEnabled(self, ext_id: str, enabled: bool) -> None:
        self._active.setdefault("extensions", {})[ext_id] = bool(enabled)
        sync = {"dlna": "dlna_enabled", "smb": "smb_enabled",
                "auto_resume": "remember_position"}
        if ext_id in sync:
            self._active[sync[ext_id]] = bool(enabled)
        self._save()
        self.settingsChanged.emit()

    @Slot(str, result=bool)
    def isExtensionEnabled(self, ext_id: str) -> bool:
        return bool(self._active.get("extensions", {}).get(ext_id, True))

    # --- Toolbar Customization ---
    @Slot("QVariantList")
    def setToolbarButtons(self, buttons: list[str]) -> None:
        if hasattr(buttons, "toVariant"):
            buttons = buttons.toVariant()
        cleaned = [str(b) for b in buttons if str(b) in ALL_TOOLBAR_BUTTONS]
        self._active["toolbar_buttons"] = cleaned
        self._save()
        self.toolbarChanged.emit()
        self.settingsChanged.emit()

    @Slot(str)
    def applyToolbarPreset(self, preset_name: str) -> None:
        if preset_name in TOOLBAR_PRESETS:
            self.setToolbarButtons(list(TOOLBAR_PRESETS[preset_name]))

    @Slot(int, int)
    def moveToolbarButton(self, from_idx: int, to_idx: int) -> None:
        btns = list(self.toolbarButtons)
        if 0 <= from_idx < len(btns) and 0 <= to_idx < len(btns):
            item = btns.pop(from_idx)
            btns.insert(to_idx, item)
            self.setToolbarButtons(btns)

    @Slot(str)
    def toggleToolbarButton(self, btn_id: str) -> None:
        btns = list(self.toolbarButtons)
        if btn_id in btns:
            btns.remove(btn_id)
        elif btn_id in ALL_TOOLBAR_BUTTONS:
            btns.append(btn_id)
        self.setToolbarButtons(btns)

    # --- Shortcuts ---
    @Slot(str, str)
    def setShortcut(self, action: str, new_key: str) -> None:
        sc = self._active.setdefault("shortcuts", copy.deepcopy(DEFAULT_SHORTCUTS))
        if action in sc:
            sc[action]["key"] = new_key
            self._save()
            self.shortcutsChanged.emit()
            self.settingsChanged.emit()

    @Slot()
    def resetShortcuts(self) -> None:
        self._active["shortcuts"] = copy.deepcopy(DEFAULT_SHORTCUTS)
        self._save()
        self.shortcutsChanged.emit()
        self.settingsChanged.emit()

    @Slot(str, result=str)
    def actionForKey(self, key_seq: str) -> str:
        norm = key_seq.strip().lower()
        for action, data in self._active.get("shortcuts", DEFAULT_SHORTCUTS).items():
            if data["key"].strip().lower() == norm:
                return action
        return ""

    # --- Watched Folders ---
    @Slot(str)
    def addWatchedFolder(self, folder: str) -> None:
        folder = os.path.normpath(folder)
        folders = list(self._active.get("watched_folders", []))
        if folder and folder not in folders and os.path.isdir(folder):
            folders.append(folder)
            self._active["watched_folders"] = folders
            self._save()
            self.settingsChanged.emit()

    @Slot(str)
    def removeWatchedFolder(self, folder: str) -> None:
        folders = list(self._active.get("watched_folders", []))
        if folder in folders:
            folders.remove(folder)
            self._active["watched_folders"] = folders
            self._save()
            self.settingsChanged.emit()

    # --- Profiles ---
    @Slot(str, str, result=str)
    def createProfile(self, name: str, accent_hex: str = "#FF8800") -> str:
        name = name.strip() or "New Profile"
        pid = f"profile_{len(self._store['profiles']) + 1}_{abs(hash(name)) % 10000}"
        settings = _default_profile_settings()
        settings["accent_color"] = accent_hex
        for acc in ACCENT_PALETTE:
            if acc["hex"].lower() == accent_hex.lower():
                settings["accent_id"] = acc["id"]
                break
        settings["onboarding_completed"] = True
        settings["language"] = self._active.get("language", "en")
        self._store["profiles"][pid] = {
            "id": pid,
            "name": name,
            "avatar_color": accent_hex,
            "settings": settings,
        }
        self._save()
        self.profilesChanged.emit()
        return pid

    @Slot(str)
    def switchProfile(self, profile_id: str) -> None:
        if profile_id in self._store["profiles"]:
            self._store["active_profile"] = profile_id
            self._save()
            self.profilesChanged.emit()
            self.settingsChanged.emit()
            self.themeChanged.emit()
            self.accentChanged.emit()
            self.toolbarChanged.emit()
            self.shortcutsChanged.emit()
            self.languageRequested.emit(self._active.get("language", "en"))

    @Slot(str)
    def deleteProfile(self, profile_id: str) -> None:
        if profile_id == "default" or len(self._store["profiles"]) <= 1:
            return
        if profile_id in self._store["profiles"]:
            del self._store["profiles"][profile_id]
            if self._store["active_profile"] == profile_id:
                self._store["active_profile"] = next(iter(self._store["profiles"]))
            self._save()
            self.profilesChanged.emit()
            self.settingsChanged.emit()
            self.themeChanged.emit()
            self.accentChanged.emit()
            self.toolbarChanged.emit()
            self.shortcutsChanged.emit()

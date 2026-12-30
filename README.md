# VLC Media Player — Redesign (Qt 6 QML + libVLC)

A native Windows desktop media player combining the real **VideoLAN libVLC** playback engine with the modern translucent UI design by **Juxtopposed**.

## Highlights
- **Real libVLC Engine**: Plays virtually every video, audio, and subtitle format natively (MKV, MP4, AVI, WebM, HEVC, AV1, FLAC, MP3, Opus, HLS, RTSP, SMB/DLNA) including embedded audio & subtitle tracks.
- **Qt 6 (QML) Scene Graph UI**: GPU-composited video surface (`VlcVideoSurface`) with frameless translucent HUD, 9 Figma accent colors, Dark / Light / System themes, and **live English (LTR) + Arabic (RTL)** language switching.
- **Complete Figma Screen Coverage**:
  - **Player**: Fullscreen video canvas, Music vinyl/spectrum view, Hide UI mode, right-click context menu, drag-and-drop toolbar customizer (Standard / Minimal / Pro presets), floating Mini-Player, seekbar frame preview, green-yellow stereo audio level meter.
  - **Controls & Tools**: Playback speed up to `3.0x`, A-B Loop, Chapters & Bookmarks, Sleep Timer, 10-band libVLC Graphic Equalizer with 18 built-in presets, Audio/Subtitle delay sync, Snapshots, Clip Recording, Resume Position Memory.
  - **Library**: Home (Continue Watching & Recently Added), Videos, Music (Songs / Albums / Artists / Genres), Network (DLNA/UPnP discovery + SMB share browser + saved streams), Playlists, Recents, Search & Sort, Play Queue.
  - **Settings (1048×865 Modal)**: Searchable sidebar across all 13 sections (General, Interface, Privacy, Controls, Playback, Video, Audio, Subtitles, Library, Network, Performance, Recording, Extensions) + About.
  - **Dialogs**: 3-step Onboarding, User Profiles, New Playlist, Open Network Stream, Keyboard Shortcuts editor, Add Subtitles (Current Media / Batch Folder & Playlist matcher / OpenSubtitles search).

## Running
Requires VLC 64-bit installed (default `C:\Program Files\VideoLAN\VLC`).

```powershell
# Quick launch
.\launch.bat

# Or directly via Python venv
.\.venv\Scripts\python.exe main.py
```

## Packaging as Windows `.exe`
```powershell
.\build_exe.ps1
```

## Attribution
- **UI/UX Design**: Based on [VLC Redesign](https://www.figma.com/community/file/1691465999134370980/vlc-redesign) by **Juxtopposed**, licensed under **Creative Commons Attribution 4.0 International (CC BY 4.0)**.
- **Media Engine**: Powered by **VideoLAN libVLC** (LGPL) and **Qt 6 / PySide6**.

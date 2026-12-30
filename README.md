# VLC Media Player — Redesign (Qt 6 QML + libVLC)

A native Windows desktop media player pairing the real **VideoLAN libVLC** playback engine with a modern translucent Qt 6 (QML) interface inspired by **Juxtopposed's VLC Redesign**.

## Features

### Playback & Navigation
- **Real libVLC Engine (`VlcVideoSurface`)**: GPU-composited RV32 Scene Graph video rendering with translucent floating QML HUD overlays (no HWND z-order clipping).
- **Precision Controls**: Frame-by-frame advance (`E`), Jump to Time (`Ctrl+T`), VLC short/medium/long jumps (`Shift`/`Alt`/`Ctrl` + arrows), playback speed `0.25x–4.0x` (fine ±0.1x and coarse ±0.25x), A-B Loop, real chapter/title descriptions, Bookmarks, Sleep Timer, Snapshots, synchronized Clip Recording with live elapsed timer, Always on Top, Minimal Interface, Mini-Player, and Resume Position memory.
- **Windows Integration**: Single-instance IPC (`QLocalServer`), Windows Taskbar playback progress (`ITaskbarList3`), hardware media keys (`WM_APPCOMMAND`), 8-edge frameless window resizing, and remembered window size/position.

### Video & Audio
- **Video Effects**: Live Brightness, Contrast, Saturation, Hue, and Gamma adjustments; Aspect Ratio (`A`), Crop (`C`), Zoom (`Z`), Deinterlacing (`D` with yadif/blend/bob/linear/x), Rotate/Flip Transform, Sharpen, multi-video track selection, Teletext page entry, and interactive 360° drag viewpoint.
- **Audio & Real-Time Metering**: Real stereo PCM RMS level meter via libVLC `audio_set_callbacks` + `QtMultimedia.QAudioSink`, 10-band libVLC Graphic Equalizer with 18 built-in presets, Output Device picker, Stereo Mode (Stereo/Mono/Left/Right/Reverse/Dolby), Compressor, Spatializer, Volume Normalization, Pitch-preserving speed, and Audio/Subtitle track synchronization (`J`/`K`, `G`/`H`).

### Subtitles
- Embedded MKV/MP4 tracks + external `.srt`, `.vtt`, `.ass`, `.ssa`, `.sub` files.
- **Subtitle Encoding** (`UTF-8`, `Windows-1256` Arabic, `Windows-1252`, `ISO-8859-6`), font size, color, background opacity, vertical margin, and **Subtitle Timeline marks on the seekbar**.
- **OpenSubtitles REST API v1**: Moviehash-first + query search with OS keyring API key storage, plus batch auto-matching for folders and playlists.

### Library, Playlists & Network
- **Library**: Home (Continue Watching & Recently Added), Videos (background duration parsing & queued thumbnails), Music (Songs / Albums / Artists / Genres), Playlists (create, play, export `.m3u8`/`.xspf`), Recents, instant cached search & sort, and Drag & Drop files/folders.
- **Sources & Streaming**: Open Files, Folders, `.m3u`/`.m3u8`/`.pls`/`.xspf`/`.cue` playlists, URLs with subitems, Discs (DVD/Blu-ray/Audio CD + DVD navigation), DirectShow Camera/Screen Capture, SMB shares, real UPnP/DLNA ContentDirectory browsing, Icecast Internet Radio, Convert/Save transcoding, HTTP stream output, and Chromecast (`RendererDiscoverer`).
- **Tools**: Media Information (`Ctrl+I`: editable metadata, codec tracks, live 1s stats), libVLC Messages & Logs (`Ctrl+Shift+M`), 3-step Onboarding, User Profiles, Customizable Toolbar, 9 Figma Accent Colors, Dark/Light/System theme, and live **English (LTR) / Arabic (RTL)** switching.

## Keyboard Shortcuts

| Action | Default Key | Action | Default Key |
| --- | --- | --- | --- |
| Play / Pause | `Space` | Open Media File | `Ctrl+O` |
| Stop | `S` | Open Network Stream | `Ctrl+N` |
| Next Frame | `E` | Open Disc | `Ctrl+D` |
| Fullscreen / Exit | `F` / `Esc` | Open Capture Device | `Ctrl+Shift+C` |
| Mute / Volume | `M` / `Up`/`Down` (`Ctrl+Up`/`Down`) | Media Information | `Ctrl+I` |
| Skip Back / Forward | `Left` / `Right` | Messages & Logs | `Ctrl+Shift+M` |
| Jump ±3s / ±10s / ±1m | `Shift` / `Alt` / `Ctrl` + Arrows | Play Queue | `Ctrl+L` |
| Jump to Time / Show Time | `Ctrl+T` / `T` | Mini Player | `Ctrl+M` |
| Speed ±0.25x / ±0.1x / 1x | `[` `]` / `-` `+` / `=` | Minimal Interface | `Ctrl+H` |
| Next / Prev Subtitle | `V` / `Shift+V` | Settings | `Ctrl+,` |
| Cycle Audio / Aspect / Crop / Zoom / Deinterlace | `B` / `A` / `C` / `Z` / `D` | Snapshot / Record | `Shift+S` / `Shift+R` |
| Audio Delay ±50ms | `J` / `K` | A-B Loop | `L` |
| Subtitle Delay ±50ms | `G` / `H` | Add Bookmark | `Ctrl+B` |

## Requirements & Running
- Windows 10/11 (64-bit)
- Python 3.11+ (`pip install -r requirements.txt`)
- VideoLAN VLC 64-bit installed at `C:\Program Files\VideoLAN\VLC` (or bundled in `vlc/` beside the executable)

```powershell
# Launch app
.\launch.bat

# Or via Python venv
.\.venv\Scripts\python.exe main.py

# Run automated smoke test
.\.venv\Scripts\python.exe tests\smoke_test.py
```

## Packaging as Standalone Windows `.exe`
```powershell
.\build_exe.ps1
```
This bundles `qml/`, `assets/` (including Inter fonts), and the local `libVLC` runtime (`libvlc.dll`, `libvlccore.dll`, `plugins/`, `lua/`) into `dist\VLC-Redesign\`.

Optional per-user Explorer "Open with" registration (HKCU only):
```powershell
.\tools\register_file_types.ps1
```

## Attribution & Licenses
- **UI/UX Design**: Based on [VLC Redesign](https://www.figma.com/community/file/1691465999134370980/vlc-redesign) by **Juxtopposed**, licensed under **Creative Commons Attribution 4.0 International (CC BY 4.0)**.
- **Media Engine**: Powered by **VideoLAN libVLC** (LGPL v2.1+) and **Qt 6 / PySide6** (LGPL v3).
- **Typography**: **Inter** by Rasmus Andersson (SIL Open Font License 1.1, see `assets/fonts/LICENSE-Inter.txt`).

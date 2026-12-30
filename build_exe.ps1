# Build standalone Windows executable for VLC Redesign (Qt6 QML + libVLC)
$ErrorActionPreference = "Stop"
cd "G:\THE BEST MEDIA PLAYER"

.\.venv\Scripts\python.exe -m pip install pyinstaller

.\.venv\Scripts\pyinstaller.exe `
    --noconfirm `
    --windowed `
    --name "VLC-Redesign" `
    --add-data "qml;qml" `
    --add-data "assets;assets" `
    --hidden-import "vlc" `
    --hidden-import "mutagen" `
    main.py

Write-Host "Build finished! Executable at: G:\THE BEST MEDIA PLAYER\dist\VLC-Redesign\VLC-Redesign.exe"

# Build standalone Windows executable for VLC Redesign (Qt6 QML + libVLC)
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

.\.venv\Scripts\python.exe -m pip install pyinstaller

.\.venv\Scripts\pyinstaller.exe `
    --noconfirm `
    --windowed `
    --name "VLC-Redesign" `
    --add-data "qml;qml" `
    --add-data "assets;assets" `
    --hidden-import "keyring" `
    --hidden-import "vlc" `
    --hidden-import "mutagen" `
    main.py

Write-Host "Build finished! Executable at: $PSScriptRoot\dist\VLC-Redesign\VLC-Redesign.exe"

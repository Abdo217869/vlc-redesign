# Build standalone Windows executable for VLC Redesign (Qt6 QML + libVLC)
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

.\.venv\Scripts\python.exe -m pip install -q pyinstaller

.\.venv\Scripts\pyinstaller.exe `
    --noconfirm `
    --windowed `
    --name "VLC-Redesign" `
    --add-data "qml;qml" `
    --add-data "assets;assets" `
    --hidden-import "keyring" `
    --hidden-import "vlc" `
    --hidden-import "mutagen" `
    --hidden-import "yt_dlp" `
    --hidden-import "PySide6.QtMultimedia" `
    --hidden-import "PySide6.QtNetwork" `
    main.py

# Bundle local libVLC runtime (libvlc.dll, libvlccore.dll, plugins/) into dist\VLC-Redesign\vlc\
$VlcSrc = "C:\Program Files\VideoLAN\VLC"
$VlcDst = Join-Path $PSScriptRoot "dist\VLC-Redesign\vlc"
if (Test-Path (Join-Path $VlcSrc "libvlc.dll")) {
    New-Item -ItemType Directory -Force -Path $VlcDst | Out-Null
    Copy-Item (Join-Path $VlcSrc "libvlc.dll") $VlcDst -Force
    Copy-Item (Join-Path $VlcSrc "libvlccore.dll") $VlcDst -Force
    if (Test-Path (Join-Path $VlcSrc "plugins")) {
        Copy-Item (Join-Path $VlcSrc "plugins") (Join-Path $VlcDst "plugins") -Recurse -Force
    }
    if (Test-Path (Join-Path $VlcSrc "lua")) {
        Copy-Item (Join-Path $VlcSrc "lua") (Join-Path $VlcDst "lua") -Recurse -Force
    }
    Write-Host "Bundled libVLC runtime into: $VlcDst"
} else {
    Write-Warning "libVLC not found at $VlcSrc - dist exe will expect VLC installed on target system."
}

Write-Host "Build finished! Executable at: $PSScriptRoot\dist\VLC-Redesign\VLC-Redesign.exe"

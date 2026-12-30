# Optional per-user file associations for VLC Redesign (HKCU only - never touches HKLM)
# Run manually if you want "Open with VLC Redesign" in Windows Explorer.
$ErrorActionPreference = "Stop"

$AppRoot = Split-Path -Parent $PSScriptRoot
$ExePath = Join-Path $AppRoot "dist\VLC-Redesign\VLC-Redesign.exe"
if (-not (Test-Path $ExePath)) {
    $PyW = Join-Path $AppRoot ".venv\Scripts\pythonw.exe"
    $MainPy = Join-Path $AppRoot "main.py"
    $Command = "`"$PyW`" `"$MainPy`" `"%1`""
} else {
    $Command = "`"$ExePath`" `"%1`""
}

$ProgId = "VLCRedesign.MediaFile"
$Base = "HKCU:\Software\Classes"

New-Item -Path "$Base\$ProgId" -Force | Out-Null
Set-ItemProperty -Path "$Base\$ProgId" -Name "(Default)" -Value "VLC Redesign Media File"
New-Item -Path "$Base\$ProgId\shell\open\command" -Force | Out-Null
Set-ItemProperty -Path "$Base\$ProgId\shell\open\command" -Name "(Default)" -Value $Command

$Extensions = @(
    ".mp4", ".mkv", ".avi", ".mov", ".webm", ".wmv", ".flv", ".m4v", ".ts",
    ".mp3", ".flac", ".wav", ".ogg", ".opus", ".aac", ".m4a",
    ".m3u", ".m3u8", ".pls", ".xspf"
)

foreach ($ext in $Extensions) {
    $key = "$Base\$ext\OpenWithProgids"
    New-Item -Path $key -Force | Out-Null
    New-ItemProperty -Path $key -Name $ProgId -PropertyType String -Value "" -Force | Out-Null
}

Write-Host "Registered per-user Open With entries under HKCU for $($Extensions.Count) extensions."

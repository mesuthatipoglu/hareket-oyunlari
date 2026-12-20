#!/bin/bash
# Builds the Windows package: build/windows/ (game .exe + .pck, KinectBridge, CameraBridge)
# and build/HareketOyunlari-Windows.zip. Needs: godot 4.8 + Windows export templates, dotnet 8 SDK, zip.
set -e
cd "$(dirname "$0")/.."
rm -rf build/windows
mkdir -p build/windows/CameraBridge
(cd game && godot --headless --export-release "Windows Desktop" ../build/windows/HareketOyunlari.exe)
dotnet build bridge/KinectBridge -c Release -o build/windows/KinectBridge
rm -f build/windows/KinectBridge/*.pdb
cp bridge/CameraBridge/camera_bridge.py tools/windows/kamera_kur.bat build/windows/CameraBridge/
cp tools/windows/BENIOKU.txt build/windows/
(cd build && rm -f HareketOyunlari-Windows.zip && zip -qr HareketOyunlari-Windows.zip windows)
ls -la build/HareketOyunlari-Windows.zip

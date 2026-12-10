#!/bin/zsh
# HexCam.app derler. Kullanım: ./build.sh  (sonra HexCam.app'i /Applications'a sürükleyebilirsin)
set -e
cd "$(dirname "$0")"
APP=HexCam.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
swiftc -O -o "$APP/Contents/MacOS/HexCam" main.swift -framework AppKit -framework AVFoundation -framework CoreImage
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>HexCam</string>
  <key>CFBundleDisplayName</key><string>HexCam</string>
  <key>CFBundleIdentifier</key><string>local.hexcam</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleExecutable</key><string>HexCam</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>LSUIElement</key><true/>
  <key>NSCameraUsageDescription</key><string>HexCam, kameranı ekranda ayna gibi göstermek için kameraya erişir. Görüntü hiçbir yere kaydedilmez ya da gönderilmez.</string>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
EOF
# Kalıcı yerel imza: bu Mac'te "Hex Dev" anahtar zinciri varsa onunla imzala (izinler her derlemede sıfırlanmaz).
# Yoksa (ör. GitHub'dan indiren biri) ad-hoc imzayla devam eder.
HEXKC="$HOME/Library/Application Support/HexSigning/hex-signing.keychain-db"
if [[ -f "$HEXKC" ]]; then
  security unlock-keychain -p "$(cat "$(dirname "$HEXKC")/keychain-password")" "$HEXKC"
  SIGN=(--keychain "$HEXKC" --sign "Hex Dev")
else
  SIGN=(--sign -)
fi
codesign --force "${SIGN[@]}" "$APP" >/dev/null 2>&1 || true
echo "Hazır: $(pwd)/$APP"

# Uygulamalar klasörüne kur ve başlat (--no-install verilirse yalnızca derler).
if [[ "${1:-}" != "--no-install" ]]; then
  pkill -x HexCam 2>/dev/null || true
  sleep 0.5
  rm -rf "/Applications/HexCam.app"
  cp -R "$APP" "/Applications/HexCam.app"
  open "/Applications/HexCam.app"
  echo "Kuruldu: /Applications/HexCam.app"
fi

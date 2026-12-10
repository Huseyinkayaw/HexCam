# HexCam

A camera mirror for the macOS menu bar. Click the icon to open a live camera window; click it again (or press Esc / ⌘W) to close it, and the camera turns off.

## How to install & open
Requires macOS 14+ on an Apple Silicon Mac (M1 or later).

1. **[⬇ Download HexCam.dmg](https://github.com/Huseyinkayaw/HexCam/raw/main/release/HexCam.dmg)**
2. Open the DMG and drag **HexCam** into the **Applications** folder.
3. Open HexCam. Because the app is free and not notarized by Apple, macOS shows *"HexCam" Not Opened — Apple could not verify…*. Click **Done**.
4. Open **System Settings → Privacy & Security**, scroll down to *"HexCam" was blocked…* and click **Open Anyway**, then enter your Mac password. You only need to do this once.
5. Click the camera icon in the menu bar and allow **Camera** access when asked.

Prefer Terminal? Steps 3–4 can be replaced with:

```bash
xattr -dr com.apple.quarantine /Applications/HexCam.app
```

SHA-256 of the DMG: `92d18308fc5eb0d90ae37c128df75db46b387724aa6c6963051f5cdfee1cf3b8`

Updates are signed with the same identity, so the permissions you granted stay in place after updating.

## Features
- Live camera window you can move anywhere and resize from its edges; it keeps the camera's aspect ratio and remembers where you left it
- Controls appear when you hover over the window:
  - Mirror on/off (M)
  - Zoom 1×–4× (buttons, ⌘+ / ⌘−, or pinch on the trackpad; ⌘0 resets)
  - Take a photo (Space), optionally with a 3-second timer (T); photos are saved as you see them to `~/Pictures/HexCam`
  - Center Stage auto-framing (C) on cameras that support it
  - macOS video effects: Portrait, Studio Light, backgrounds (E)
- Right-click (or ⌥-click) the icon: choose the camera (built-in, external or Continuity Camera), always on top, launch at login
- The camera runs only while the window is open

## Privacy & security
- Makes no network connections. Nothing is uploaded; photos are saved only when you press the shutter, and only to `~/Pictures/HexCam`.
- No third-party code; uses only Apple's frameworks.
- Asks for camera access the first time; manage it in System Settings → Privacy & Security → Camera.

## Build from source
Requires macOS 14+ and Xcode Command Line Tools.

```bash
./build.sh     # builds HexCam.app
./release.sh   # builds, checks the signature, creates release/HexCam.dmg
```

## Türkçe
Menü çubuğunda kamera aynası. Simgeye tıkla: canlı kamera penceresi açılır. Tekrar tıkla (ya da Esc / ⌘W): kapanır ve kamera da kapanır.

**Kurulum ve ilk açılış** (macOS 14+, Apple Silicon / M1 ve üstü)

1. **[⬇ HexCam.dmg dosyasını indirin](https://github.com/Huseyinkayaw/HexCam/raw/main/release/HexCam.dmg)**
2. DMG'yi açın ve **HexCam**'i **Uygulamalar** klasörüne sürükleyin.
3. HexCam'i açın. Uygulama ücretsiz olduğu ve Apple tarafından onaylanmadığı için macOS *"HexCam" Açılmadı — Apple … doğrulayamadı* uyarısı gösterir. **Bitti**'ye basın.
4. **Sistem Ayarları → Gizlilik ve Güvenlik**'i açın, aşağı inip *"HexCam" engellendi* satırındaki **Yine de Aç**'a tıklayın ve Mac şifrenizi girin. Bu yalnızca bir kez yapılır.
5. Menü çubuğundaki kamera simgesine tıklayın, istendiğinde **Kamera** iznini verin.

Terminal kullanıyorsanız 3–4. adımların yerine: `xattr -dr com.apple.quarantine /Applications/HexCam.app`

DMG SHA-256: `92d18308fc5eb0d90ae37c128df75db46b387724aa6c6963051f5cdfee1cf3b8`

Güncellemeler aynı imzayla yayınlanır: verdiğiniz izinler güncellemeden sonra da korunur.

**Özellikler**
- Pencereyi istediğin yere taşı, kenarlarından boyutlandır; kameranın oranını korur ve yerini hatırlar
- Üzerine gelince kontroller çıkar: aynalama (M), yakınlaştırma 1×–4× (düğmeler, ⌘+ / ⌘−, trackpad'de sıkıştırma; ⌘0 sıfırlar), fotoğraf (Boşluk) ve 3 saniye zamanlayıcı (T), Center Stage otomatik çerçeveleme (C, destekleyen kameralarda), macOS video efektleri (E)
- Fotoğraflar ekranda gördüğün gibi `~/Pictures/HexCam` klasörüne kaydedilir
- Simgeye sağ tık: kamera seçimi, her zaman üstte, girişte başlatma
- İnternete bağlanmaz, üçüncü taraf kod kullanmaz; kamera yalnızca pencere açıkken çalışır

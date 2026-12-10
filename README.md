<p align="center"><img src="docs/icon.png" width="128" height="128" alt="HexCam icon"></p>

<h1 align="center">HexCam</h1>

<p align="center">A <b>camera mirror</b> for the macOS menu bar. Click the icon to open a live camera window; click it again (or press Esc / ⌘W) to close it, and the camera turns off.</p>

<p align="center"><a href="https://github.com/Huseyinkayaw/HexCam/raw/main/release/HexCam.dmg"><b>⬇ Download HexCam.dmg</b></a> &nbsp;·&nbsp; macOS 14+ &nbsp;·&nbsp; Apple Silicon &nbsp;·&nbsp; Free &amp; open source &nbsp;·&nbsp; <a href="#türkçe">Türkçe</a></p>

![HexCam](docs/screenshot.png)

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

SHA-256 of the DMG: `a4b0b7034f35a7e26c9614e08c7b62303accc65a2b4d65be8a0051c4a798b551`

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

## Lightweight
- Memory: about 23 MB while the window is closed.
- With the camera open: about 120 MB and about 5% CPU. The live image is drawn by macOS directly, without copying frames.
- The full-resolution photo output (about 150 MB more) is attached only when the controls appear or you take a photo, and is detached 20 s later.
- Closing the window stops the camera and releases the camera pipeline.

Measured on an Apple Silicon Mac with macOS’s own per-process counters (the “Memory” column in Activity Monitor).

## Privacy & security
- Makes no network connections. Nothing is uploaded; photos are saved only when you press the shutter, and only to `~/Pictures/HexCam`.
- No third-party code; uses only Apple's frameworks.
- Asks for camera access the first time; manage it in System Settings → Privacy & Security → Camera.

## Build from source
Requirements: macOS 14+, Apple Silicon, Xcode Command Line Tools.

```bash
./build.sh               # build and install to /Applications
./build.sh --no-install  # build only
./release.sh             # build, verify the signature, create release/HexCam.dmg
```

## More Hex apps
[HexDock](https://github.com/Huseyinkayaw/HexDock) · [HexNote](https://github.com/Huseyinkayaw/HexNote) · [HexClipboard](https://github.com/Huseyinkayaw/HexClipboard) · [HexShot](https://github.com/Huseyinkayaw/HexShot)

---

## Türkçe

<p align="center">macOS menü çubuğunda çalışan bir <b>kamera aynası</b>. Simgeye tıklayın: canlı kamera penceresi açılır. Tekrar tıklayın (ya da Esc / ⌘W): pencere kapanır ve kamera da kapanır.</p>

<p align="center"><a href="https://github.com/Huseyinkayaw/HexCam/raw/main/release/HexCam.dmg"><b>⬇ HexCam.dmg dosyasını indirin</b></a> &nbsp;·&nbsp; macOS 14+ &nbsp;·&nbsp; Apple Silicon &nbsp;·&nbsp; Ücretsiz ve açık kaynak</p>

**Kurulum ve ilk açılış** (macOS 14+, Apple Silicon / M1 ve üstü)

1. **[⬇ HexCam.dmg dosyasını indirin](https://github.com/Huseyinkayaw/HexCam/raw/main/release/HexCam.dmg)**
2. DMG'yi açın ve **HexCam**'ı **Uygulamalar** klasörüne sürükleyin.
3. HexCam'ı açın. Uygulama ücretsiz olduğu ve Apple tarafından onaylanmadığı için macOS *"HexCam" Açılmadı — Apple … doğrulayamadı* uyarısı gösterir. **Bitti**'ye basın.
4. **Sistem Ayarları → Gizlilik ve Güvenlik**'i açın, aşağı inip *"HexCam" engellendi* satırındaki **Yine de Aç**'a tıklayın ve Mac şifrenizi girin. Bu yalnızca bir kez yapılır.
5. Menü çubuğundaki kamera simgesine tıklayın, istendiğinde **Kamera** iznini verin.

Terminal kullanıyorsanız 3–4. adımların yerine: `xattr -dr com.apple.quarantine /Applications/HexCam.app`

DMG SHA-256: `a4b0b7034f35a7e26c9614e08c7b62303accc65a2b4d65be8a0051c4a798b551`

Güncellemeler aynı imzayla yayınlanır: verdiğiniz izinler güncellemeden sonra da korunur.

**Özellikler**
- Canlı kamera penceresi: istediğiniz yere taşıyın, kenarlarından boyutlandırın; kameranın oranını korur ve yerini hatırlar
- Pencerenin üzerine gelince kontroller çıkar:
  - Aynalama (M)
  - Yakınlaştırma 1×–4× (düğmeler, ⌘+ / ⌘− ya da trackpad'de sıkıştırma; ⌘0 sıfırlar)
  - Fotoğraf (Boşluk), isterseniz 3 saniye zamanlayıcıyla (T); fotoğraflar ekranda gördüğünüz gibi `~/Pictures/HexCam` klasörüne kaydedilir
  - Center Stage otomatik çerçeveleme (C, destekleyen kameralarda)
  - macOS video efektleri: Portre, Stüdyo Işığı, arka planlar (E)
- Simgeye sağ tık (ya da ⌥ tık): kamera seçimi (dahili, harici ya da Süreklilik Kamerası), her zaman üstte, girişte başlatma
- Kamera yalnızca pencere açıkken çalışır

**Hafiflik**
- Bellek: pencere kapalıyken yaklaşık 23 MB.
- Kamera açıkken: yaklaşık 120 MB ve yaklaşık %5 işlemci. Canlı görüntüyü kareleri kopyalamadan doğrudan macOS çizer.
- Tam çözünürlüklü fotoğraf çıktısı (yaklaşık 150 MB daha) yalnızca kontroller görününce ya da fotoğraf çekerken bağlanır, 20 saniye sonra ayrılır.
- Pencere kapanınca kamera durur ve kamera altyapısı bellekten bırakılır.

Apple Silicon bir Mac'te macOS'un işlem başına sayaçlarıyla ölçülmüştür (Etkinlik Monitörü'ndeki “Bellek” sütunu).

**Gizlilik ve güvenlik**
- İnternete bağlanmaz. Hiçbir şey yüklenmez; fotoğraf yalnızca deklanşöre bastığınızda ve yalnızca `~/Pictures/HexCam` klasörüne kaydedilir.
- Üçüncü taraf kod kullanmaz; yalnızca Apple'ın kendi çerçevelerini kullanır.
- Kamera iznini ilk açılışta sorar; Sistem Ayarları → Gizlilik ve Güvenlik → Kamera'dan yönetebilirsiniz.

**Kaynaktan derleme:** macOS 14+, Apple Silicon ve Xcode Command Line Tools gerekir. `./build.sh` derler ve `/Applications`'a kurar; `./build.sh --no-install` yalnızca derler; `./release.sh` imzayı doğrular ve `release/HexCam.dmg` kurulum dosyasını üretir.

**Diğer Hex uygulamaları:** [HexDock](https://github.com/Huseyinkayaw/HexDock) · [HexNote](https://github.com/Huseyinkayaw/HexNote) · [HexClipboard](https://github.com/Huseyinkayaw/HexClipboard) · [HexShot](https://github.com/Huseyinkayaw/HexShot)

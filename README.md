# HexCam

A tiny camera mirror in the macOS menu bar. Click the icon to see yourself before a call; click anywhere else (or press Esc) and it closes, and the camera turns off.

## Features
- One click on the menu bar icon shows a rounded live camera preview right under it
- Mirrored like a mirror (can be turned off)
- Pick the camera (built-in, external or Continuity Camera), three preview sizes
- Right-click (or ⌥-click) the icon for options; launch at login
- The camera runs only while the preview is open

## Privacy & security
- Makes no network connections. Nothing is recorded or saved.
- Asks for camera access the first time; manage it in System Settings → Privacy & Security → Camera.

## Build from source
Requires macOS 14+ and Xcode Command Line Tools.

```bash
./build.sh   # builds HexCam.app
```

## Türkçe
Menü çubuğunda küçük bir kamera aynası. Görüşmeden önce kendine bakmak için simgeye tıkla; başka bir yere tıklayınca ya da Esc'ye basınca kapanır ve kamera da kapanır.

- Simgeye tek tıkla: hemen altında yuvarlak köşeli canlı kamera görüntüsü
- Ayna gibi ters gösterir (kapatılabilir)
- Kamera seçimi (dahili, harici, Süreklilik Kamerası), üç boyut
- Seçenekler için simgeye sağ tık (ya da ⌥ tık); girişte başlatma
- Kamera yalnızca görüntü açıkken çalışır; internete bağlanmaz, hiçbir şey kaydetmez

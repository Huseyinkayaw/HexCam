// HexCam — kamera aynası.
// Menü çubuğundaki simgeye tıkla: kamera penceresi açılır/kapanır. Pencereyi istediğin yere taşı,
// kenarlarından boyutlandır; yerini hatırlar. Üzerine gelince alttan kontroller çıkar:
// aynalama, yakınlaştırma, fotoğraf (zamanlayıcılı), Center Stage (otomatik çerçeveleme), video efektleri.
// Kamera yalnızca pencere açıkken çalışır.
import AppKit
import AVFoundation
import CoreImage
import ServiceManagement

let defaults = UserDefaults.standard
let photoDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures/HexCam", isDirectory: true)

// MARK: - Kamera

/// Tek bir fotoğraf çekimi (macOS'un kendi fotoğraf çıktısı; yalnızca deklanşöre basınca çalışır).
final class PhotoTaker: NSObject, AVCapturePhotoCaptureDelegate {
    let done: (CIImage?) -> Void
    init(done: @escaping (CIImage?) -> Void) { self.done = done }
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let img = photo.fileDataRepresentation().flatMap { CIImage(data: $0, options: [.applyOrientationProperty: true]) }
        DispatchQueue.main.async { self.done(img) }
    }
}

/// Görüntü oranı: kameranın bu orandaki en yüksek çözünürlüklü formatı seçilir.
enum Shape: String, CaseIterable {
    case wide, standard, square
    var title: String { switch self { case .wide: "16:9 Geniş"; case .standard: "4:3"; case .square: "Kare" } }
    var ratio: Double { switch self { case .wide: 16.0 / 9; case .standard: 4.0 / 3; case .square: 1 } }
}

final class Camera {
    let session = AVCaptureSession()
    let photoOutput = AVCapturePhotoOutput()
    private var takers: [PhotoTaker] = []
    private let queue = DispatchQueue(label: "hexcam.session")
    private var input: AVCaptureDeviceInput?
    var device: AVCaptureDevice? { input?.device }

    /// Fotoğraf çıktısı yalnızca çekim sırasında bağlı: kamera açıkken sürekli bağlı durması ~110 MB bellek
    /// ve fazladan işlemci harcıyordu. Son çekimden 20 sn sonra ayrılır (art arda çekimler beklemez).
    private var photoAttached = false
    private var detachWork: DispatchWorkItem?
    private var chosenFormat: AVCaptureDevice.Format?

    private func applyChosenFormat() {
        guard let d = input?.device, let f = chosenFormat, d.activeFormat != f, (try? d.lockForConfiguration()) != nil else { return }
        d.activeFormat = f
        d.unlockForConfiguration()
    }

    /// Fotoğraf çıktısını bağlar (bağlı değilse) ve 20 sn sonra ayırmayı planlar. Oturum kuyruğunda çağrılır.
    private func attachPhotoOutput() {
        detachWork?.cancel()
        if !photoAttached, session.isRunning, session.canAddOutput(photoOutput) {
            session.beginConfiguration()
            session.addOutput(photoOutput)
            session.commitConfiguration()
            applyChosenFormat()   // çıktı eklenince oturum formatı geri yazabiliyor
            photoAttached = true
        }
        let w = DispatchWorkItem { [weak self] in self?.detachPhotoOutput() }
        detachWork = w
        queue.asyncAfter(deadline: .now() + 20, execute: w)
    }

    /// Kontroller görününce çağrılır: deklanşöre basılmadan çıktı hazır olsun (ilk çekim ~0,5 sn gecikmesin).
    func preparePhoto() { queue.async { [self] in attachPhotoOutput() } }

    func takePhoto(_ done: @escaping (CIImage?) -> Void) {
        queue.async { [self] in
            guard session.isRunning else { DispatchQueue.main.async { done(nil) }; return }
            attachPhotoOutput()
            if let d = input?.device, let maxDim = Self.largest(d.activeFormat.supportedMaxPhotoDimensions) {
                photoOutput.maxPhotoDimensions = maxDim
            }
            var t: PhotoTaker!
            t = PhotoTaker { [weak self] img in
                self?.queue.async { self?.takers.removeAll { $0 === t } }
                done(img)
            }
            takers.append(t)
            let settings = AVCapturePhotoSettings()
            settings.maxPhotoDimensions = photoOutput.maxPhotoDimensions
            photoOutput.capturePhoto(with: settings, delegate: t)
        }
    }

    private static func largest(_ dims: [CMVideoDimensions]) -> CMVideoDimensions? {
        var best: CMVideoDimensions?
        var bestArea = 0
        for d in dims {
            let area = Int(d.width) * Int(d.height)
            if area > bestArea { bestArea = area; best = d }
        }
        return best
    }

    private func detachPhotoOutput() {
        guard photoAttached, takers.isEmpty else { return }
        session.beginConfiguration()
        session.removeOutput(photoOutput)
        session.commitConfiguration()
        applyChosenFormat()
        photoAttached = false
    }

    static func devices() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
                                         mediaType: .video, position: .unspecified).devices
    }

    static func preferredDevice() -> AVCaptureDevice? {
        let all = devices()
        if let id = defaults.string(forKey: "cameraID"), let d = all.first(where: { $0.uniqueID == id }) { return d }
        return all.first(where: { $0.deviceType == .builtInWideAngleCamera }) ?? AVCaptureDevice.default(for: .video) ?? all.first
    }

    /// Kamerayı başlatır; tamamlanınca görüntü boyutunu (en-boy oranı için) bildirir.
    var shape: Shape = .wide

    /// Bu orana en yakın, yatay (ya da kare) formatlar içinde en çok pikselli olanı; eşitlikte kare hızı yüksek olan.
    static func bestFormat(_ d: AVCaptureDevice, shape: Shape) -> AVCaptureDevice.Format? {
        let cands = d.formats.compactMap { f -> (AVCaptureDevice.Format, Int32, Int32, Double)? in
            let dim = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            guard dim.width >= dim.height else { return nil }
            let fps = f.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0
            return (f, dim.width, dim.height, fps)
        }
        let err: ((AVCaptureDevice.Format, Int32, Int32, Double)) -> Double = { abs(Double($0.1) / Double($0.2) - shape.ratio) }
        guard let bestErr = cands.map(err).min() else { return nil }
        let near = cands.filter { err($0) - bestErr < 0.02 && $0.3 >= 24 }
        return (near.isEmpty ? cands.filter { err($0) - bestErr < 0.02 } : near)
            .max { (Int($0.1) * Int($0.2), $0.3) < (Int($1.1) * Int($1.2), $1.3) }?.0
    }

    func start(completion: @escaping (CGSize?) -> Void) {
        queue.async { [self] in
            guard let dev = Self.preferredDevice() else { DispatchQueue.main.async { completion(nil) }; return }
            session.beginConfiguration()
            // Hazır kalite ayarı (.high) kullanılmıyor: format aşağıda elle seçiliyor (seçilen orandaki en yüksek çözünürlük).
            if input?.device.uniqueID != dev.uniqueID {
                if let old = input { session.removeInput(old) }
                if let new = try? AVCaptureDeviceInput(device: dev), session.canAddInput(new) {
                    session.addInput(new); input = new
                } else { input = nil }
            }
            session.commitConfiguration()
            if input != nil && !session.isRunning { session.startRunning() }
            // 16:9'da kameranın kendi varsayılan formatına dokunulmaz. Başka bir oran seçildiyse format, kamera
            // başladıktan SONRA seçilir (macOS başlatırken önceden seçilen formatı geri yazıyor). Kare hızı ve
            // pozlama macOS'un kendi otomatik ayarlarında kalır (kilitlenmez).
            if let d = input?.device, let f = Self.bestFormat(d, shape: shape), f != d.activeFormat {
                let cur = CMVideoFormatDescriptionGetDimensions(d.activeFormat.formatDescription)
                let new = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
                let curRatio: Double = Double(cur.width) / Double(cur.height)
                let newRatio: Double = Double(new.width) / Double(new.height)
                let sameShape = abs(curRatio - newRatio) < 0.02
                let curArea: Int = Int(cur.width) * Int(cur.height)
                let newArea: Int = Int(new.width) * Int(new.height)
                if !sameShape || newArea > curArea {
                    if (try? d.lockForConfiguration()) != nil {
                        d.activeFormat = f
                        d.unlockForConfiguration()
                    }
                }
            }
            chosenFormat = input?.device.activeFormat

            var size: CGSize?
            if let d = input?.device {
                let dim = CMVideoFormatDescriptionGetDimensions(d.activeFormat.formatDescription)
                size = CGSize(width: Int(dim.width), height: Int(dim.height))
            }
            DispatchQueue.main.async { completion(size) }
        }
    }

    func stop(_ done: @escaping () -> Void = {}) {
        queue.async { [self] in
            detachWork?.cancel()
            if session.isRunning { session.stopRunning() }
            session.beginConfiguration()
            for i in session.inputs { session.removeInput(i) }
            for o in session.outputs { session.removeOutput(o) }
            session.commitConfiguration()
            input = nil
            photoAttached = false
            DispatchQueue.main.async(execute: done)
        }
    }
}

// MARK: - Görünüm

/// Yuvarlak, cam zeminli simge düğmesi.
/// Kontrol çubuğu düğmesi. Tüm simgeler aynı görsel boyutta: her simge 17 pt'lik kareye orantılı sığdırılıp
/// tam ortaya çizilir (SF simgelerinin kendi iç boşlukları farklı olduğu için kendi boyutlarında çizilince
/// kimi büyük, kimi küçük, kimi kayık görünüyordu).
final class RoundButton: NSButton {
    enum Kind { case icon, small, shutter }
    var onClick: (() -> Void)?
    private var hover = false { didSet { needsDisplay = true } }
    private var pressed = false { didSet { needsDisplay = true } }
    var isOn = false { didSet { needsDisplay = true } }
    let kind: Kind
    private var symbol: NSImage?

    init(symbol: String?, help: String, kind: Kind = .icon) {
        self.kind = kind
        super.init(frame: .zero)
        isBordered = false
        title = ""
        toolTip = help
        setAccessibilityLabel(help)
        if let symbol { setSymbol(symbol) }
        target = self
        action = #selector(fire)
        translatesAutoresizingMaskIntoConstraints = false
        let s: CGFloat = kind == .shutter ? 46 : (kind == .small ? 26 : 32)
        widthAnchor.constraint(equalToConstant: s).isActive = true
        heightAnchor.constraint(equalToConstant: s).isActive = true
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    required init?(coder: NSCoder) { fatalError() }

    func setSymbol(_ name: String) {
        let cfg = NSImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        symbol = NSImage(systemSymbolName: name, accessibilityDescription: toolTip)?.withSymbolConfiguration(cfg)
        needsDisplay = true
    }

    @objc private func fire() { onClick?() }
    override func mouseEntered(with event: NSEvent) { hover = true }
    override func mouseExited(with event: NSEvent) { hover = false }
    override func mouseDown(with event: NSEvent) { pressed = true; super.mouseDown(with: event); pressed = false }
    override var mouseDownCanMoveWindow: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let b = bounds
        if kind == .shutter {
            // Klasik deklanşör: beyaz halka + içte beyaz daire (simge yok).
            let ring = NSBezierPath(ovalIn: b.insetBy(dx: 1.5, dy: 1.5))
            ring.lineWidth = 3
            NSColor.white.setStroke(); ring.stroke()
            let inner = NSBezierPath(ovalIn: b.insetBy(dx: pressed ? 8 : 6, dy: pressed ? 8 : 6))
            NSColor.white.withAlphaComponent(pressed ? 0.7 : (hover ? 1 : 0.92)).setFill(); inner.fill()
            return
        }
        let bg: CGFloat = isOn ? 0.92 : (pressed ? 0.28 : (hover ? 0.16 : 0))
        if bg > 0 {
            NSColor.white.withAlphaComponent(bg).setFill()
            NSBezierPath(ovalIn: b.insetBy(dx: 1, dy: 1)).fill()
        }
        guard let img = symbol else { return }
        let box: CGFloat = kind == .small ? 13 : 17
        let k = min(box / img.size.width, box / img.size.height)
        let sz = NSSize(width: img.size.width * k, height: img.size.height * k)
        let r = NSRect(x: (b.width - sz.width) / 2, y: (b.height - sz.height) / 2, width: sz.width, height: sz.height)
        let tinted = NSImage(size: sz, flipped: false) { rect in
            img.draw(in: rect)
            (self.isOn ? NSColor.black : NSColor.white).set()
            rect.fill(using: .sourceAtop)
            return true
        }
        tinted.draw(in: r)
    }
}

/// Kontrol çubuğundaki ince dikey ayırıcı.
final class BarDivider: NSView {
    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.white.withAlphaComponent(0.18).cgColor
        translatesAutoresizingMaskIntoConstraints = false
        widthAnchor.constraint(equalToConstant: 1).isActive = true
        heightAnchor.constraint(equalToConstant: 20).isActive = true
    }
    required init?(coder: NSCoder) { fatalError() }
}

/// Kamera görüntüsü + üzerine gelince beliren kontroller.
final class CamView: NSView {
    let preview: AVCaptureVideoPreviewLayer
    private let videoHost = NSView()
    let message = NSTextField(wrappingLabelWithString: "")
    let settingsButton = NSButton(title: "Ayarları Aç", target: nil, action: nil)
    let bar = NSVisualEffectView()
    let zoomLabel = NSTextField(labelWithString: "1×")
    let flash = NSView()
    let countdown = NSTextField(labelWithString: "")
    let toast = NSTextField(labelWithString: "")
    var onZoomGesture: ((CGFloat) -> Void)?
    /// Kontroller göründüğünde (fare pencerenin üzerinde): fotoğraf çekimi için hazırlık.
    var onReveal: (() -> Void)?
    private var hideWork: DispatchWorkItem?

    init() {
        // Oturum pencere açılınca bağlanır, kapanınca ayrılır (kamera altyapısı bellekte kalmasın).
        preview = AVCaptureVideoPreviewLayer()
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor

        videoHost.wantsLayer = true
        videoHost.layer?.masksToBounds = true
        videoHost.translatesAutoresizingMaskIntoConstraints = false
        preview.videoGravity = .resizeAspectFill
        videoHost.layer?.addSublayer(preview)
        addSubview(videoHost)

        message.alignment = .center
        message.textColor = .white
        message.font = .systemFont(ofSize: 13, weight: .medium)
        settingsButton.bezelStyle = .rounded
        settingsButton.target = self
        settingsButton.action = #selector(openSettings)

        flash.wantsLayer = true
        flash.layer?.backgroundColor = NSColor.white.cgColor
        flash.alphaValue = 0

        countdown.font = .systemFont(ofSize: 96, weight: .bold)
        countdown.textColor = .white
        countdown.alignment = .center
        countdown.shadow = { let s = NSShadow(); s.shadowBlurRadius = 12; s.shadowColor = .black.withAlphaComponent(0.6); return s }()

        toast.font = .systemFont(ofSize: 12, weight: .semibold)
        toast.textColor = .white
        toast.alignment = .center
        toast.wantsLayer = true
        toast.drawsBackground = true
        toast.backgroundColor = NSColor.black.withAlphaComponent(0.55)
        toast.layer?.cornerRadius = 8
        toast.alphaValue = 0

        bar.material = .hudWindow
        bar.blendingMode = .withinWindow
        bar.state = .active
        bar.appearance = NSAppearance(named: .vibrantDark)
        bar.wantsLayer = true
        bar.layer?.cornerRadius = 31
        bar.layer?.cornerCurve = .continuous
        bar.layer?.masksToBounds = true

        zoomLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        zoomLabel.textColor = .white
        zoomLabel.alignment = .center
        zoomLabel.translatesAutoresizingMaskIntoConstraints = false
        zoomLabel.widthAnchor.constraint(equalToConstant: 34).isActive = true

        for v in [message, settingsButton, flash, countdown, toast, bar] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        message.isHidden = true
        settingsButton.isHidden = true
        countdown.isHidden = true

        NSLayoutConstraint.activate([
            videoHost.leadingAnchor.constraint(equalTo: leadingAnchor),
            videoHost.trailingAnchor.constraint(equalTo: trailingAnchor),
            videoHost.topAnchor.constraint(equalTo: topAnchor),
            videoHost.bottomAnchor.constraint(equalTo: bottomAnchor),
            flash.leadingAnchor.constraint(equalTo: leadingAnchor),
            flash.trailingAnchor.constraint(equalTo: trailingAnchor),
            flash.topAnchor.constraint(equalTo: topAnchor),
            flash.bottomAnchor.constraint(equalTo: bottomAnchor),
            message.centerXAnchor.constraint(equalTo: centerXAnchor),
            message.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -14),
            message.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -40),
            settingsButton.centerXAnchor.constraint(equalTo: centerXAnchor),
            settingsButton.topAnchor.constraint(equalTo: message.bottomAnchor, constant: 10),
            countdown.centerXAnchor.constraint(equalTo: centerXAnchor),
            countdown.centerYAnchor.constraint(equalTo: centerYAnchor),
            toast.centerXAnchor.constraint(equalTo: centerXAnchor),
            toast.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            bar.centerXAnchor.constraint(equalTo: centerXAnchor),
            bar.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -12),
            bar.heightAnchor.constraint(equalToConstant: 62),
        ])
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
                                       owner: self))
        bar.alphaValue = 0
        // Görünmeyen katmanlar tamamen gizli: canlı görüntünün üstünde saydam da olsa duran bulanık cam,
        // sistemin her karede bulanıklığı yeniden hesaplamasına yol açar.
        bar.isHidden = true
        flash.isHidden = true
        toast.isHidden = true
    }
    required init?(coder: NSCoder) { fatalError() }

    /// Düzen: [sol grup] — deklanşör — [sağ grup]. Sol ve sağ gruplar eşit genişlikte tutulur,
    /// böylece deklanşör çubuğun tam ortasında kalır.
    func setControls(left: [NSView], shutter: NSView, right: [NSView]) {
        func group(_ v: [NSView], gravity: NSStackView.Gravity) -> NSView {
            let wrap = NSView()
            wrap.translatesAutoresizingMaskIntoConstraints = false
            let st = NSStackView(views: v)
            st.spacing = 4
            st.translatesAutoresizingMaskIntoConstraints = false
            wrap.addSubview(st)
            NSLayoutConstraint.activate([
                st.centerYAnchor.constraint(equalTo: wrap.centerYAnchor),
                st.topAnchor.constraint(greaterThanOrEqualTo: wrap.topAnchor),
                gravity == .trailing ? st.trailingAnchor.constraint(equalTo: wrap.trailingAnchor)
                                     : st.leadingAnchor.constraint(equalTo: wrap.leadingAnchor),
                gravity == .trailing ? st.leadingAnchor.constraint(greaterThanOrEqualTo: wrap.leadingAnchor)
                                     : st.trailingAnchor.constraint(lessThanOrEqualTo: wrap.trailingAnchor),
            ])
            return wrap
        }
        let l = group(left, gravity: .trailing), r = group(right, gravity: .leading)
        let row = NSStackView(views: [l, shutter, r])
        row.spacing = 14
        row.edgeInsets = NSEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        row.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(row)
        NSLayoutConstraint.activate([
            l.widthAnchor.constraint(equalTo: r.widthAnchor),
            l.heightAnchor.constraint(equalToConstant: 32), r.heightAnchor.constraint(equalToConstant: 32),
            row.leadingAnchor.constraint(equalTo: bar.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: bar.trailingAnchor),
            row.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
        ])
    }

    /// Yakınlaştırma: "−  1×  +" tek bir kapsül içinde.
    func zoomCapsule(out: NSView, plus: NSView) -> NSView {
        let cap = NSView()
        cap.wantsLayer = true
        cap.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.10).cgColor
        cap.layer?.cornerRadius = 16
        cap.translatesAutoresizingMaskIntoConstraints = false
        let st = NSStackView(views: [out, zoomLabel, plus])
        st.spacing = 0
        st.edgeInsets = NSEdgeInsets(top: 0, left: 3, bottom: 0, right: 3)
        st.translatesAutoresizingMaskIntoConstraints = false
        cap.addSubview(st)
        NSLayoutConstraint.activate([
            st.leadingAnchor.constraint(equalTo: cap.leadingAnchor), st.trailingAnchor.constraint(equalTo: cap.trailingAnchor),
            st.centerYAnchor.constraint(equalTo: cap.centerYAnchor), cap.heightAnchor.constraint(equalToConstant: 32),
        ])
        return cap
    }

    override var mouseDownCanMoveWindow: Bool { true }

    /// Elle eklenen katmanlar Retina ekranda kendiliğinden 2× çizilmez: ekranın ölçeğini ver, yoksa görüntü bulanık olur.
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        preview.contentsScale = window?.backingScaleFactor ?? 2
    }

    override func layout() {
        super.layout()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        preview.contentsScale = window?.backingScaleFactor ?? 2
        let t = preview.affineTransform()
        preview.setAffineTransform(.identity)
        preview.frame = videoHost.bounds
        preview.setAffineTransform(t)
        CATransaction.commit()
    }

    func setZoom(_ z: CGFloat, animated: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(0.15)
        preview.setAffineTransform(CGAffineTransform(scaleX: z, y: z))
        CATransaction.commit()
        zoomLabel.stringValue = z == z.rounded() ? "\(Int(z))×" : String(format: "%.1f×", z)
    }

    func setMirrored(_ on: Bool) {
        guard let c = preview.connection, c.isVideoMirroringSupported else { return }
        c.automaticallyAdjustsVideoMirroring = false
        c.isVideoMirrored = on
    }

    func show(problem: String?, settings: Bool = false) {
        message.stringValue = problem ?? ""
        message.isHidden = problem == nil
        settingsButton.isHidden = !settings
    }

    func flashShutter() {
        flash.isHidden = false
        flash.alphaValue = 0.85
        NSAnimationContext.runAnimationGroup({ c in c.duration = 0.35; flash.animator().alphaValue = 0 },
                                             completionHandler: { [weak self] in self?.flash.isHidden = true })
    }

    func showToast(_ text: String) {
        toast.stringValue = "  \(text)  "
        toast.isHidden = false
        toast.alphaValue = 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            NSAnimationContext.runAnimationGroup({ c in c.duration = 0.3; self?.toast.animator().alphaValue = 0 },
                                                 completionHandler: { [weak self] in
                                                     if self?.toast.alphaValue == 0 { self?.toast.isHidden = true } })
        }
    }

    // Kontroller: fare pencerenin üzerindeyken görünür, 2 sn hareketsiz kalınca kaybolur.
    private func reveal() {
        hideWork?.cancel()
        bar.isHidden = false
        if bar.alphaValue < 1 { onReveal?() }
        if bar.alphaValue < 1 { NSAnimationContext.runAnimationGroup { c in c.duration = 0.15; bar.animator().alphaValue = 1 } }
        let w = DispatchWorkItem { [weak self] in self?.conceal() }
        hideWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: w)
    }
    private func conceal() {
        if let w = window, bar.frame.contains(convert(w.mouseLocationOutsideOfEventStream, from: nil)) {
            reveal(); return   // fare kontrollerin üzerindeyse saklama
        }
        NSAnimationContext.runAnimationGroup({ c in c.duration = 0.3; bar.animator().alphaValue = 0 },
                                             completionHandler: { [weak self] in
                                                 if let self, bar.alphaValue == 0 { bar.isHidden = true } })
    }
    override func mouseEntered(with event: NSEvent) { reveal() }
    override func mouseMoved(with event: NSEvent) { reveal() }
    override func mouseExited(with event: NSEvent) { hideWork?.cancel(); conceal() }

    // İki parmakla sıkıştır: yakınlaştır/uzaklaştır.
    override func magnify(with event: NSEvent) { onZoomGesture?(event.magnification) }

    @objc func openSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Camera")!)
    }
}

/// Başlık çubuğu görünmeyen, arka planından taşınan pencere. Klavye kısayolları burada.
final class CamWindow: NSWindow {
    var keyHandler: ((NSEvent) -> Bool)?
    override var canBecomeKey: Bool { true }
    override func keyDown(with event: NSEvent) { if keyHandler?(event) != true { super.keyDown(with: event) } }
    override func cancelOperation(_ sender: Any?) { performClose(nil) }
}

// MARK: - Uygulama

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var statusItem: NSStatusItem!
    /// Kamera altyapısı (oturum, aygıt, tamponlar) yalnızca pencere açıkken var; kapanınca tamamen bırakılır.
    /// Önceden uygulama boyunca yaşıyordu: kamera bir kez açıldıktan sonra ~180 MB bellekte kalıyordu.
    private var cam: Camera?
    var camera: Camera {
        if let c = cam { return c }
        let c = Camera()
        cam = c
        view.preview.session = c.session
        return c
    }
    var window: CamWindow!
    var view: CamView!
    var zoom: CGFloat = 1
    var timerOn: Bool { get { defaults.bool(forKey: "timer") } set { defaults.set(newValue, forKey: "timer") } }
    var counting = false
    /// Fotoğraf kaydı için; ilk çekimde kurulur, pencere kapanınca bırakılır.
    private var ciContextStore: CIContext?
    var ciContext: CIContext {
        if let c = ciContextStore { return c }
        let c = CIContext(); ciContextStore = c; return c
    }

    var mirrorButton: RoundButton!
    var timerButton: RoundButton!
    var stageButton: RoundButton!

    var shape: Shape {
        get { Shape(rawValue: defaults.string(forKey: "shape") ?? "") ?? .wide }
        set { defaults.set(newValue.rawValue, forKey: "shape"); if window.isVisible { startCamera() } }
    }

    var mirrored: Bool {
        get { defaults.object(forKey: "mirrored") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "mirrored"); view.setMirrored(newValue); mirrorButton.isOn = !newValue }
    }
    var onTop: Bool {
        get { defaults.object(forKey: "onTop") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "onTop"); window.level = newValue ? .floating : .normal }
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let b = statusItem.button {
            b.image = NSImage(systemSymbolName: "web.camera", accessibilityDescription: "HexCam")
            b.target = self
            b.action = #selector(clicked(_:))
            b.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        buildWindow()
        // Center Stage'i uygulama kontrol etsin (destekleyen kameralarda).
        AVCaptureDevice.centerStageControlMode = .cooperative
        // Center Stage görüntüyü kırpıp büyüttüğü için detayı düşürür: HexCam'de yalnızca kullanıcı açarsa açık.
        AVCaptureDevice.isCenterStageEnabled = defaults.bool(forKey: "centerStage")
    }

    func buildWindow() {
        window = CamWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 270),
                           styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
                           backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { window.standardWindowButton(b)?.isHidden = true }
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.level = onTop ? .floating : .normal
        window.minSize = NSSize(width: 240, height: 135)
        window.delegate = self
        window.backgroundColor = .black
        window.keyHandler = { [weak self] e in self?.handleKey(e) ?? false }

        view = CamView()
        view.onReveal = { [weak self] in self?.camera.preparePhoto() }
        view.onZoomGesture = { [weak self] m in guard let self else { return }; setZoom(zoom * (1 + m), animated: false) }
        window.contentView = view

        mirrorButton = RoundButton(symbol: "arrow.left.and.right.righttriangle.left.righttriangle.right", help: "Aynala (M)")
        mirrorButton.onClick = { [weak self] in self?.mirrored.toggle() }
        let zoomOut = RoundButton(symbol: "minus", help: "Uzaklaştır (⌘−)", kind: .small)
        zoomOut.onClick = { [weak self] in guard let self else { return }; setZoom(zoom - 0.5, animated: true) }
        let zoomIn = RoundButton(symbol: "plus", help: "Yakınlaştır (⌘+)", kind: .small)
        zoomIn.onClick = { [weak self] in guard let self else { return }; setZoom(zoom + 0.5, animated: true) }
        let shutter = RoundButton(symbol: nil, help: "Fotoğraf çek (Boşluk)", kind: .shutter)
        shutter.onClick = { [weak self] in self?.takePhoto() }
        timerButton = RoundButton(symbol: "timer", help: "3 saniye zamanlayıcı (T)")
        timerButton.onClick = { [weak self] in guard let self else { return }; timerOn.toggle(); timerButton.isOn = timerOn }
        timerButton.isOn = timerOn
        stageButton = RoundButton(symbol: "person.crop.rectangle", help: "Center Stage — otomatik çerçeveleme (C)")
        stageButton.onClick = { [weak self] in self?.toggleCenterStage() }
        let effects = RoundButton(symbol: "wand.and.stars", help: "Video efektleri: Portre, Stüdyo Işığı, Arka Plan… (E)")
        effects.onClick = { AVCaptureDevice.showSystemUserInterface(.videoEffects) }
        let folder = RoundButton(symbol: "photo.on.rectangle", help: "Fotoğrafları göster")
        folder.onClick = { [weak self] in self?.openPhotos() }
        view.setControls(left: [view.zoomCapsule(out: zoomOut, plus: zoomIn), BarDivider(), mirrorButton],
                         shutter: shutter,
                         right: [timerButton, stageButton, effects, BarDivider(), folder])
        mirrorButton.isOn = !mirrored
        view.setZoom(1, animated: false)

        // Konum/boyut hatırlansın; ilk açılışta menü çubuğu simgesinin altında.
        if !window.setFrameUsingName("HexCamWindow") { placeUnderStatusItem() }
        window.setFrameAutosaveName("HexCamWindow")
    }

    func placeUnderStatusItem() {
        guard let b = statusItem.button, let bw = b.window else { window.center(); return }
        let r = bw.convertToScreen(b.convert(b.bounds, to: nil))
        let s = window.frame.size
        let screen = bw.screen?.visibleFrame ?? NSScreen.main!.visibleFrame
        let x = min(max(r.midX - s.width / 2, screen.minX + 8), screen.maxX - s.width - 8)
        window.setFrameOrigin(NSPoint(x: x, y: r.minY - s.height - 8))
    }

    // MARK: Aç / kapat

    @objc func clicked(_ sender: NSStatusBarButton) {
        let e = NSApp.currentEvent
        if e?.type == .rightMouseUp || e?.modifierFlags.contains(.option) == true || e?.modifierFlags.contains(.control) == true {
            showMenu()
        } else if window.isVisible {
            window.performClose(nil)
        } else {
            open()
        }
    }

    func open() {
        // Pencere ekran dışında kaldıysa (ekran çıkarıldı vb.) simgenin altına getir.
        if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(window.frame) }) { placeUnderStatusItem() }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        statusItem.button?.highlight(true)

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: startCamera()
        case .notDetermined:
            view.show(problem: "Kamera izni bekleniyor…")
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async { [self] in
                    if ok { startCamera() } else { view.show(problem: "HexCam'in kameraya erişim izni yok.", settings: true) }
                }
            }
        default:
            view.show(problem: "HexCam'in kameraya erişim izni yok.\nSistem Ayarları → Gizlilik ve Güvenlik → Kamera", settings: true)
        }
    }

    func startCamera() {
        AVCaptureDevice.isCenterStageEnabled = defaults.bool(forKey: "centerStage")
        view.show(problem: nil)
        camera.shape = shape
        camera.start { [self] size in
            guard let size else { view.show(problem: "Kamera bulunamadı."); return }
            view.setMirrored(mirrored)
            // Pencere kameranın en-boy oranında kalsın (boyutlandırırken de).
            window.contentAspectRatio = size
            let f = window.frame
            let h = (f.width * size.height / size.width).rounded()
            if abs(h - f.height) > 1 { window.setFrame(NSRect(x: f.minX, y: f.maxY - h, width: f.width, height: h), display: true) }
            updateStageButton()
        }
    }

    func windowWillClose(_ notification: Notification) {
        statusItem.button?.highlight(false)
        view.preview.session = nil
        ciContextStore = nil
        if let c = cam {
            cam = nil
            // Oturum kendi kuyruğunda durdurulur; ardından nesne bırakılır ve boşalan bellek sisteme geri verilir.
            c.stop {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { _ = malloc_zone_pressure_relief(nil, 0) }
            }
        }
    }

    // MARK: Kontroller

    func setZoom(_ z: CGFloat, animated: Bool) {
        zoom = min(max(z, 1), 4)
        view.setZoom(zoom, animated: animated)
    }

    func handleKey(_ e: NSEvent) -> Bool {
        let cmd = e.modifierFlags.contains(.command)
        switch e.charactersIgnoringModifiers?.lowercased() {
        case " ": takePhoto()
        case "m" where !cmd: mirrored.toggle()
        case "t" where !cmd: timerOn.toggle(); timerButton.isOn = timerOn
        case "c" where !cmd: toggleCenterStage()
        case "e" where !cmd: AVCaptureDevice.showSystemUserInterface(.videoEffects)
        case "+", "=": setZoom(zoom + 0.5, animated: true)
        case "-": setZoom(zoom - 0.5, animated: true)
        case "0" where cmd: setZoom(1, animated: true)
        case "w" where cmd: window.performClose(nil)
        default: return false
        }
        return true
    }

    var centerStageSupported: Bool { cam?.device?.activeFormat.isCenterStageSupported ?? false }

    func updateStageButton() {
        stageButton.isHidden = !centerStageSupported
        stageButton.isOn = centerStageSupported && AVCaptureDevice.isCenterStageEnabled
    }

    func toggleCenterStage() {
        guard centerStageSupported else { view.showToast("Bu kamera Center Stage desteklemiyor"); return }
        AVCaptureDevice.isCenterStageEnabled.toggle()
        defaults.set(AVCaptureDevice.isCenterStageEnabled, forKey: "centerStage")
        updateStageButton()
        view.showToast(AVCaptureDevice.isCenterStageEnabled ? "Center Stage açık" : "Center Stage kapalı")
    }

    // MARK: Fotoğraf

    func takePhoto() {
        guard !counting else { return }
        if timerOn {
            counting = true
            countdown(3)
        } else {
            capture()
        }
    }

    private func countdown(_ n: Int) {
        if n == 0 {
            view.countdown.isHidden = true
            counting = false
            capture()
            return
        }
        view.countdown.stringValue = "\(n)"
        view.countdown.isHidden = false
        NSSound(named: "Tink")?.play()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.countdown(n - 1) }
    }

    /// Ekranda görüneni kaydeder: aynalama ve yakınlaştırma dahil, pencerenin en-boy oranında.
    private func capture() {
        view.flashShutter()
        if let s = NSSound(contentsOfFile: "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/Shutter.aif",
                           byReference: true) { s.play() }
        camera.takePhoto { [weak self] img in
            guard let self else { return }
            guard let img else { view.showToast("Fotoğraf çekilemedi"); return }
            save(img)
        }
    }

    private func save(_ photo: CIImage) {
        var img = photo
        // Fotoğraf görüntüyle aynı koordinatlarda olsun (orijin 0,0).
        img = img.transformed(by: CGAffineTransform(translationX: -img.extent.minX, y: -img.extent.minY))
        let ext = img.extent
        if mirrored {
            img = img.transformed(by: CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -ext.width, y: 0))
        }
        // Pencerenin oranında, ortadan kırp; sonra yakınlaştırma kadar daha kırp.
        let vb = view.bounds.size
        let aspect = vb.width / max(vb.height, 1)
        var w = ext.width, h = ext.width / aspect
        if h > ext.height { h = ext.height; w = h * aspect }
        w /= zoom; h /= zoom
        let crop = CGRect(x: ext.midX - w / 2, y: ext.midY - h / 2, width: w, height: h).integral
        img = img.cropped(to: crop)
        guard let cg = ciContext.createCGImage(img, from: img.extent) else { view.showToast("Fotoğraf çekilemedi"); return }

        let rep = NSBitmapImageRep(cgImage: cg)
        guard let data = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.92]) else { return }
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd 'saat' HH.mm.ss"
        let url = photoDir.appendingPathComponent("HexCam \(f.string(from: Date())).jpg")
        do {
            try FileManager.default.createDirectory(at: photoDir, withIntermediateDirectories: true)
            try data.write(to: url)
            view.showToast("Kaydedildi: Resimler › HexCam")
        } catch {
            view.showToast("Kaydedilemedi")
        }
    }

    func openPhotos() {
        try? FileManager.default.createDirectory(at: photoDir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(photoDir)
    }

    // MARK: Menü

    func showMenu() {
        let m = NSMenu()
        m.addItem(withTitle: window.isVisible ? "Kamerayı Kapat" : "Kamerayı Aç", action: #selector(toggleWindow), keyEquivalent: "").target = self
        m.addItem(.separator())
        let cams = Camera.devices()
        let current = Camera.preferredDevice()?.uniqueID
        if cams.isEmpty {
            m.addItem(NSMenuItem(title: "Kamera bulunamadı", action: nil, keyEquivalent: ""))
        } else {
            m.addItem(NSMenuItem.sectionHeader(title: "Kamera"))
            for d in cams {
                let i = NSMenuItem(title: d.localizedName, action: #selector(pickCamera(_:)), keyEquivalent: "")
                i.target = self; i.representedObject = d.uniqueID
                i.state = d.uniqueID == current ? .on : .off
                m.addItem(i)
            }
        }
        m.addItem(.separator())
        let mi = NSMenuItem(title: "Aynala", action: #selector(toggleMirror), keyEquivalent: "")
        mi.target = self; mi.state = mirrored ? .on : .off
        m.addItem(mi)
        let shapeItem = NSMenuItem(title: "Görüntü Oranı", action: nil, keyEquivalent: "")
        let sm = NSMenu()
        for sh in Shape.allCases {
            let i = NSMenuItem(title: sh.title, action: #selector(pickShape(_:)), keyEquivalent: "")
            i.target = self; i.representedObject = sh.rawValue; i.state = sh == shape ? .on : .off
            sm.addItem(i)
        }
        shapeItem.submenu = sm
        m.addItem(shapeItem)
        let ti = NSMenuItem(title: "Her Zaman Üstte", action: #selector(toggleOnTop), keyEquivalent: "")
        ti.target = self; ti.state = onTop ? .on : .off
        m.addItem(ti)
        m.addItem(withTitle: "Pencereyi Simgenin Altına Getir", action: #selector(resetPosition), keyEquivalent: "").target = self
        m.addItem(withTitle: "Fotoğrafları Göster", action: #selector(showPhotos), keyEquivalent: "").target = self
        m.addItem(.separator())
        let li = NSMenuItem(title: "Girişte Başlat", action: #selector(toggleLogin), keyEquivalent: "")
        li.target = self; li.state = SMAppService.mainApp.status == .enabled ? .on : .off
        m.addItem(li)
        m.addItem(.separator())
        m.addItem(NSMenuItem(title: "HexCam'den Çık", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = m
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc func toggleWindow() { if window.isVisible { window.performClose(nil) } else { open() } }
    @objc func pickCamera(_ s: NSMenuItem) {
        defaults.set(s.representedObject as? String, forKey: "cameraID")
        if window.isVisible { startCamera() }
    }
    @objc func toggleMirror() { mirrored.toggle() }
    @objc func pickShape(_ s: NSMenuItem) { if let r = s.representedObject as? String, let v = Shape(rawValue: r) { shape = v } }
    @objc func toggleOnTop() { onTop.toggle() }
    @objc func resetPosition() { placeUnderStatusItem(); if !window.isVisible { open() } }
    @objc func showPhotos() { openPhotos() }
    @objc func toggleLogin() {
        let svc = SMAppService.mainApp
        do { if svc.status == .enabled { try svc.unregister() } else { try svc.register() } }
        catch { NSSound.beep() }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

// HexCam — menü çubuğundan tek tıkla kamera aynası.
// Simgeye tıkla: kameran yuvarlak köşeli küçük bir pencerede açılır. Dışarı tıkla ya da Esc: kapanır, kamera da kapanır.
// Sağ tık (ya da ⌥ tık): kamera seçimi, aynalama, boyut, girişte başlatma.
import AppKit
import AVFoundation
import ServiceManagement

let defaults = UserDefaults.standard

enum PreviewSize: String, CaseIterable {
    case small, medium, large
    var title: String { switch self { case .small: "Küçük"; case .medium: "Orta"; case .large: "Büyük" } }
    var size: NSSize {
        switch self {
        case .small: NSSize(width: 256, height: 192)
        case .medium: NSSize(width: 352, height: 264)
        case .large: NSSize(width: 480, height: 360)
        }
    }
}

/// Kamera oturumu: yalnızca pencere açıkken çalışır (yeşil ışık pencere kapanınca söner).
final class Camera {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "hexcam.session")
    private var input: AVCaptureDeviceInput?

    static func devices() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
                                         mediaType: .video, position: .unspecified).devices
    }

    static func preferredDevice() -> AVCaptureDevice? {
        let all = devices()
        if let id = defaults.string(forKey: "cameraID"), let d = all.first(where: { $0.uniqueID == id }) { return d }
        return all.first(where: { $0.deviceType == .builtInWideAngleCamera }) ?? AVCaptureDevice.default(for: .video) ?? all.first
    }

    func start(completion: @escaping (Bool) -> Void) {
        queue.async { [self] in
            guard let device = Self.preferredDevice() else { DispatchQueue.main.async { completion(false) }; return }
            session.beginConfiguration()
            session.sessionPreset = .high
            if input?.device.uniqueID != device.uniqueID {
                if let old = input { session.removeInput(old) }
                if let new = try? AVCaptureDeviceInput(device: device), session.canAddInput(new) {
                    session.addInput(new); input = new
                } else { input = nil }
            }
            session.commitConfiguration()
            if input != nil && !session.isRunning { session.startRunning() }
            let ok = input != nil
            DispatchQueue.main.async { completion(ok) }
        }
    }

    func stop() { queue.async { [self] in if session.isRunning { session.stopRunning() } } }
}

/// Kamera görüntüsü: yuvarlak köşeli, kenarında ince çizgi.
final class PreviewView: NSView {
    let layerPreview: AVCaptureVideoPreviewLayer
    let message = NSTextField(wrappingLabelWithString: "")
    let settingsButton = NSButton(title: "Ayarları Aç", target: nil, action: nil)

    init(session: AVCaptureSession) {
        layerPreview = AVCaptureVideoPreviewLayer(session: session)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.cornerRadius = 18
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        layer?.borderColor = NSColor.white.withAlphaComponent(0.14).cgColor
        layerPreview.videoGravity = .resizeAspectFill
        layer?.addSublayer(layerPreview)

        message.alignment = .center
        message.textColor = .white
        message.font = .systemFont(ofSize: 13, weight: .medium)
        settingsButton.bezelStyle = .rounded
        settingsButton.target = self
        settingsButton.action = #selector(openSettings)
        for v in [message, settingsButton] as [NSView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            v.isHidden = true
            addSubview(v)
        }
        NSLayoutConstraint.activate([
            message.centerXAnchor.constraint(equalTo: centerXAnchor),
            message.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -14),
            message.widthAnchor.constraint(lessThanOrEqualTo: widthAnchor, constant: -40),
            settingsButton.centerXAnchor.constraint(equalTo: centerXAnchor),
            settingsButton.topAnchor.constraint(equalTo: message.bottomAnchor, constant: 10),
        ])
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        layerPreview.frame = bounds
        CATransaction.commit()
    }

    func setMirrored(_ on: Bool) {
        guard let c = layerPreview.connection, c.isVideoMirroringSupported else { return }
        c.automaticallyAdjustsVideoMirroring = false
        c.isVideoMirrored = on
    }

    func show(problem: String?, settings: Bool = false) {
        message.stringValue = problem ?? ""
        message.isHidden = problem == nil
        settingsButton.isHidden = !settings
    }

    @objc func openSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Camera")!)
    }
}

final class MirrorPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { orderOut(nil); onClose?() }
    var onClose: (() -> Void)?
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    var statusItem: NSStatusItem!
    let camera = Camera()
    var panel: MirrorPanel!
    var preview: PreviewView!
    var clickMonitor: Any?

    var mirrored: Bool {
        get { defaults.object(forKey: "mirrored") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "mirrored"); preview.setMirrored(newValue) }
    }
    var previewSize: PreviewSize {
        get { PreviewSize(rawValue: defaults.string(forKey: "size") ?? "") ?? .medium }
        set { defaults.set(newValue.rawValue, forKey: "size"); if panel.isVisible { position() } }
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let b = statusItem.button {
            b.image = NSImage(systemSymbolName: "web.camera", accessibilityDescription: "HexCam")
            b.target = self
            b.action = #selector(clicked(_:))
            b.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        panel = MirrorPanel(contentRect: NSRect(origin: .zero, size: previewSize.size),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = false
        panel.onClose = { [weak self] in self?.closed() }
        preview = PreviewView(session: camera.session)
        panel.contentView = preview
    }

    @objc func clicked(_ sender: NSStatusBarButton) {
        let e = NSApp.currentEvent
        if e?.type == .rightMouseUp || e?.modifierFlags.contains(.option) == true || e?.modifierFlags.contains(.control) == true {
            showMenu()
        } else if panel.isVisible {
            hide()
        } else {
            show()
        }
    }

    func position() {
        guard let b = statusItem.button, let bw = b.window else { return }
        let r = bw.convertToScreen(b.convert(b.bounds, to: nil))
        let s = previewSize.size
        let screen = bw.screen?.visibleFrame ?? NSScreen.main!.visibleFrame
        var x = r.midX - s.width / 2
        x = min(max(x, screen.minX + 8), screen.maxX - s.width - 8)
        panel.setFrame(NSRect(x: x, y: r.minY - s.height - 6, width: s.width, height: s.height), display: true)
    }

    func show() {
        position()
        statusItem.button?.highlight(true)
        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in self?.hide() }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: startCamera()
        case .notDetermined:
            preview.show(problem: "Kamera izni bekleniyor…")
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async { [self] in
                    if ok { startCamera() } else { preview.show(problem: "HexCam'in kameraya erişim izni yok.", settings: true) }
                }
            }
        default:
            preview.show(problem: "HexCam'in kameraya erişim izni yok.\nSistem Ayarları → Gizlilik ve Güvenlik → Kamera", settings: true)
        }
    }

    func startCamera() {
        preview.show(problem: nil)
        camera.start { [self] ok in
            if ok { preview.setMirrored(mirrored) } else { preview.show(problem: "Kamera bulunamadı.") }
        }
    }

    func hide() {
        panel.orderOut(nil)
        closed()
    }

    func closed() {
        statusItem.button?.highlight(false)
        if let m = clickMonitor { NSEvent.removeMonitor(m); clickMonitor = nil }
        camera.stop()
    }

    // MARK: Menü

    func showMenu() {
        if panel.isVisible { hide() }
        let m = NSMenu()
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
        let sizeItem = NSMenuItem(title: "Boyut", action: nil, keyEquivalent: "")
        let sm = NSMenu()
        for s in PreviewSize.allCases {
            let i = NSMenuItem(title: s.title, action: #selector(pickSize(_:)), keyEquivalent: "")
            i.target = self; i.representedObject = s.rawValue; i.state = s == previewSize ? .on : .off
            sm.addItem(i)
        }
        sizeItem.submenu = sm
        m.addItem(sizeItem)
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

    @objc func pickCamera(_ s: NSMenuItem) { defaults.set(s.representedObject as? String, forKey: "cameraID") }
    @objc func toggleMirror() { mirrored.toggle() }
    @objc func pickSize(_ s: NSMenuItem) { if let r = s.representedObject as? String, let v = PreviewSize(rawValue: r) { previewSize = v } }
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

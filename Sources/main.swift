// Eye Rescue: a tiny menu bar app that flashes every screen for a few seconds
// at a set interval (default: every 20 minutes for 3 seconds) as a reminder to
// look away from the screen.

import AppKit
import ServiceManagement

// MARK: - Settings (saved between launches)

enum Settings {
    private static let d = UserDefaults.standard

    static var intervalMinutes: Int {
        get { let v = d.integer(forKey: "intervalMinutes"); return v > 0 ? v : 20 }
        set { d.set(newValue, forKey: "intervalMinutes") }
    }

    static var flashSeconds: Int {
        get { let v = d.integer(forKey: "flashSeconds"); return v > 0 ? v : 3 }
        set { d.set(newValue, forKey: "flashSeconds") }
    }

    /// When true the screen shows a steady overlay instead of flashing
    /// (for anyone sensitive to flashing light).
    static var steady: Bool {
        get { d.bool(forKey: "steady") }
        set { d.set(newValue, forKey: "steady") }
    }

    static var hasLaunchedBefore: Bool {
        get { d.bool(forKey: "hasLaunchedBefore") }
        set { d.set(newValue, forKey: "hasLaunchedBefore") }
    }
}

// MARK: - The full-screen flash

final class FlashView: NSView {
    var bright = true { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        (bright ? NSColor(calibratedWhite: 1.0, alpha: 0.92)
                : NSColor(calibratedWhite: 0.0, alpha: 0.92)).setFill()
        bounds.fill()

        let text = "Look away from the screen\nFocus on something far away for 20 seconds"
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        let size = max(28, bounds.height / 18)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: .bold),
            .foregroundColor: bright ? NSColor.black : NSColor.white,
            .paragraphStyle: style,
        ]
        let str = NSAttributedString(string: text, attributes: attrs)
        let width = bounds.width * 0.9
        let box = str.boundingRect(with: NSSize(width: width, height: bounds.height),
                                   options: [.usesLineFragmentOrigin])
        let rect = NSRect(x: (bounds.width - width) / 2,
                          y: (bounds.height - box.height) / 2,
                          width: width, height: box.height)
        str.draw(with: rect, options: [.usesLineFragmentOrigin])
    }
}

final class FlashController {
    private var windows: [NSWindow] = []
    private var views: [FlashView] = []
    private var timer: Timer?
    private(set) var isFlashing = false

    func flash(seconds: Double, steady: Bool, completion: @escaping () -> Void) {
        guard !isFlashing else { return }
        isFlashing = true

        for screen in NSScreen.screens {
            let w = NSWindow(contentRect: screen.frame, styleMask: .borderless,
                             backing: .buffered, defer: false)
            w.setFrame(screen.frame, display: false)
            // Above everything, including full-screen apps and the menu bar.
            w.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            w.ignoresMouseEvents = true   // never blocks clicks or typing
            w.isOpaque = false
            w.hasShadow = false
            w.backgroundColor = .clear
            w.isReleasedWhenClosed = false
            let v = FlashView(frame: NSRect(origin: .zero, size: screen.frame.size))
            w.contentView = v
            w.orderFrontRegardless()
            windows.append(w)
            views.append(v)
        }

        let start = Date()
        var bright = true
        // Toggle 4 times a second (2 full flashes per second): noticeable but
        // below the 3+ flashes/second range linked to photosensitivity.
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self else { return }
            if Date().timeIntervalSince(start) >= seconds {
                self.stop()
                completion()
                return
            }
            if !steady {
                bright.toggle()
                self.views.forEach {
                    $0.bright = bright
                    $0.display()   // redraw right away instead of waiting for the next screen refresh
                }
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
        windows.forEach { $0.orderOut(nil) }
        windows.removeAll()
        views.removeAll()
        isFlashing = false
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let flasher = FlashController()
    private var ticker: Timer?

    private var nextBreak = Date()
    private var pausedRemaining: TimeInterval? = nil   // set while the user has paused
    private var away = false                            // screen locked or Mac asleep

    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let pauseItem = NSMenuItem(title: "Pause", action: #selector(togglePause), keyEquivalent: "p")
    private let loginItem = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
    private let steadyItem = NSMenuItem(title: "Gentle Mode (no flashing)", action: #selector(toggleSteady), keyEquivalent: "")
    private let intervalMenu = NSMenu()
    private let durationMenu = NSMenu()

    func applicationDidFinishLaunching(_ note: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.imagePosition = .imageLeading
        buildMenu()

        // First launch: ask (never assume) before adding a login item.
        if !Settings.hasLaunchedBefore {
            Settings.hasLaunchedBefore = true
            DispatchQueue.main.async { [weak self] in self?.askAboutLogin() }
        }

        restartCountdown()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        ticker = t

        // When you lock the screen or the Mac sleeps you are already away, so
        // the countdown starts fresh when you come back.
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(wentAway), name: NSWorkspace.willSleepNotification, object: nil)
        ws.addObserver(self, selector: #selector(wentAway), name: NSWorkspace.screensDidSleepNotification, object: nil)
        ws.addObserver(self, selector: #selector(cameBack), name: NSWorkspace.didWakeNotification, object: nil)
        ws.addObserver(self, selector: #selector(cameBack), name: NSWorkspace.screensDidWakeNotification, object: nil)
        let dn = DistributedNotificationCenter.default()
        dn.addObserver(self, selector: #selector(wentAway), name: .init("com.apple.screenIsLocked"), object: nil)
        dn.addObserver(self, selector: #selector(cameBack), name: .init("com.apple.screenIsUnlocked"), object: nil)

        tick()

        #if DEBUG
        // Developer testing only (not in release builds): --flash-now
        if CommandLine.arguments.contains("--flash-now") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.startFlash() }
        }
        #endif
    }

    // MARK: Menu

    private func buildMenu() {
        let menu = NSMenu()
        menu.delegate = self
        statusLine.isEnabled = false
        menu.addItem(statusLine)
        menu.addItem(.separator())

        pauseItem.target = self
        menu.addItem(pauseItem)
        let now = NSMenuItem(title: "Flash Now (test)", action: #selector(flashNow), keyEquivalent: "f")
        now.target = self
        menu.addItem(now)
        let reset = NSMenuItem(title: "Restart Countdown", action: #selector(restartFromMenu), keyEquivalent: "r")
        reset.target = self
        menu.addItem(reset)
        menu.addItem(.separator())

        for m in [10, 15, 20, 25, 30, 45, 60] {
            let i = NSMenuItem(title: "\(m) minutes", action: #selector(pickInterval(_:)), keyEquivalent: "")
            i.target = self; i.tag = m
            intervalMenu.addItem(i)
        }
        let intervalParent = NSMenuItem(title: "Remind Me Every", action: nil, keyEquivalent: "")
        intervalParent.submenu = intervalMenu
        menu.addItem(intervalParent)

        for s in [2, 3, 5, 10] {
            let i = NSMenuItem(title: "\(s) seconds", action: #selector(pickDuration(_:)), keyEquivalent: "")
            i.target = self; i.tag = s
            durationMenu.addItem(i)
        }
        let durationParent = NSMenuItem(title: "Flash For", action: nil, keyEquivalent: "")
        durationParent.submenu = durationMenu
        menu.addItem(durationParent)

        steadyItem.target = self
        menu.addItem(steadyItem)
        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Eye Rescue", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    func menuWillOpen(_ menu: NSMenu) { refreshMenu() }

    private func refreshMenu() {
        for i in intervalMenu.items { i.state = i.tag == Settings.intervalMinutes ? .on : .off }
        for i in durationMenu.items { i.state = i.tag == Settings.flashSeconds ? .on : .off }
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        steadyItem.state = Settings.steady ? .on : .off
        pauseItem.title = pausedRemaining == nil ? "Pause" : "Resume"
        updateLabels()
    }

    private func updateLabels() {
        let button = statusItem.button
        if let r = pausedRemaining {
            button?.image = symbol("eye.slash")
            button?.title = ""
            statusLine.title = "Paused (\(format(r)) left)"
        } else {
            let r = max(0, nextBreak.timeIntervalSinceNow)
            button?.image = symbol("eye")
            button?.title = " \(Int(ceil(r / 60)))m"
            statusLine.title = "Next break in \(format(r))"
        }
    }

    private func symbol(_ name: String) -> NSImage? {
        let img = NSImage(systemSymbolName: name, accessibilityDescription: "Eye Rescue")
        img?.isTemplate = true
        return img
    }

    private func format(_ t: TimeInterval) -> String {
        let s = Int(ceil(t))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    // MARK: Timer logic

    private func restartCountdown() {
        nextBreak = Date().addingTimeInterval(TimeInterval(Settings.intervalMinutes * 60))
        if pausedRemaining != nil { pausedRemaining = TimeInterval(Settings.intervalMinutes * 60) }
    }

    private func tick() {
        if pausedRemaining == nil && !away && !flasher.isFlashing && Date() >= nextBreak {
            startFlash()
        }
        updateLabels()
    }

    private func startFlash() {
        flasher.flash(seconds: Double(Settings.flashSeconds), steady: Settings.steady) { [weak self] in
            self?.restartCountdown()
            self?.updateLabels()
        }
    }

    // MARK: Actions

    @objc private func togglePause() {
        if let r = pausedRemaining {
            nextBreak = Date().addingTimeInterval(r)
            pausedRemaining = nil
        } else {
            pausedRemaining = max(0, nextBreak.timeIntervalSinceNow)
        }
        refreshMenu()
    }

    @objc private func flashNow() { startFlash() }

    @objc private func restartFromMenu() { restartCountdown(); refreshMenu() }

    @objc private func pickInterval(_ sender: NSMenuItem) {
        Settings.intervalMinutes = sender.tag
        restartCountdown()
        refreshMenu()
    }

    @objc private func pickDuration(_ sender: NSMenuItem) {
        Settings.flashSeconds = sender.tag
        refreshMenu()
    }

    @objc private func toggleSteady() {
        Settings.steady.toggle()
        refreshMenu()
    }

    private func askAboutLogin() {
        let a = NSAlert()
        a.messageText = "Start Eye Rescue when you log in?"
        a.informativeText = "Eye Rescue lives in your menu bar (the eye icon) and reminds you to look away from the screen. You can change this any time from its menu."
        a.addButton(withTitle: "Start at Login")
        a.addButton(withTitle: "Not Now")
        NSApp.activate(ignoringOtherApps: true)
        if a.runModal() == .alertFirstButtonReturn {
            try? SMAppService.mainApp.register()
        }
        refreshMenu()
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let a = NSAlert()
            a.messageText = "Couldn't change the login setting"
            a.informativeText = "Move Eye Rescue into your Applications folder and try again.\n\n\(error.localizedDescription)"
            NSApp.activate(ignoringOtherApps: true)
            a.runModal()
        }
        refreshMenu()
    }

    @objc private func wentAway() { away = true }

    @objc private func cameBack() {
        guard away else { return }
        away = false
        restartCountdown()
        updateLabels()
    }
}

// Only one copy may run at a time (avoids two menu icons and double flashes).
if let id = Bundle.main.bundleIdentifier,
   NSRunningApplication.runningApplications(withBundleIdentifier: id)
       .contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

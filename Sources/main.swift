// Eye Rescue: a tiny menu bar app that reminds you to rest your eyes.
// Every 20 minutes (by default) it gently pulses the screen for 5 seconds, then
// dims it and counts down the rest of a 15-second break.

import AppKit
import ServiceManagement

// MARK: - Settings (saved between launches)

enum Settings {
    private static let d = UserDefaults.standard

    static var intervalMinutes: Int {
        get { let v = d.integer(forKey: "intervalMinutes"); return v > 0 ? v : 20 }
        set { d.set(newValue, forKey: "intervalMinutes") }
    }

    /// Whole break: 5 s gentle pulse + countdown for the rest.
    static var breakSeconds: Int {
        get { let v = d.integer(forKey: "breakSeconds"); return v > 0 ? v : 15 }
        set { d.set(newValue, forKey: "breakSeconds") }
    }

    static var hasLaunchedBefore: Bool {
        get { d.bool(forKey: "hasLaunchedBefore") }
        set { d.set(newValue, forKey: "hasLaunchedBefore") }
    }
}

// MARK: - The break overlay

/// Timeline of one break:
///   0 to 5 s   slow, soft pulse (one gentle swell every 2.5 s, i.e. 0.4 per second;
///              seizure guidance is to stay under 3 flashes per second)
///   5 to 6 s   smooth fade into a dimmed screen
///   6 s to end dimmed screen with a countdown, fading out over the last half second
enum BreakTimeline {
    static let pulseSeconds = 5.0
    static let pulsePeriod = 2.5
    static let blendSeconds = 1.0
    static let fadeOutSeconds = 0.5
    static let pulseLow = 0.06, pulseHigh = 0.32   // soft white overlay strength
    static let dimLevel = 0.78                      // dark overlay strength
}

final class BreakView: NSView {
    var elapsed: Double = 0
    var total: Double = 15

    override func draw(_ dirtyRect: NSRect) {
        let T = BreakTimeline.self
        let t = elapsed

        // How "dimmed" we are: 0 during the pulse, 1 once fully dimmed.
        let dim = min(1, max(0, (t - T.pulseSeconds) / T.blendSeconds))
        // Gentle swell, starting from nothing (cosine wave).
        let wave = (1 - cos(2 * Double.pi * min(t, T.pulseSeconds) / T.pulsePeriod)) / 2
        let pulseAlpha = T.pulseLow + (T.pulseHigh - T.pulseLow) * wave
        let fade = min(1, max(0, (total - t) / T.fadeOutSeconds))   // 1 until the last half second

        // Soft white for the pulse, cross-fading into dark grey for the dim phase.
        let white = 1 - dim * 0.92
        let alpha = (pulseAlpha * (1 - dim) + T.dimLevel * dim) * fade
        NSColor(calibratedWhite: white, alpha: alpha).setFill()
        bounds.fill()

        // Words: gentle reminder during the pulse, countdown when dimmed.
        let textAlpha = (0.55 + 0.45 * dim) * fade
        let textColor = dim > 0.5 ? NSColor(calibratedWhite: 1, alpha: textAlpha)
                                  : NSColor(calibratedWhite: 0.1, alpha: textAlpha)
        let shadow = NSShadow()
        shadow.shadowBlurRadius = 8
        shadow.shadowColor = dim > 0.5 ? NSColor(calibratedWhite: 0, alpha: 0.5)
                                       : NSColor(calibratedWhite: 1, alpha: 0.8)

        let small = max(22, bounds.height / 26)
        var lines: [(String, CGFloat, NSFont.Weight)] = [("Time to rest your eyes", small * 1.3, .semibold)]
        if t >= T.pulseSeconds {
            let left = max(1, Int(ceil(total - t)))
            lines = [("Look away from the screen", small * 1.2, .semibold),
                     ("\(left)", small * 4, .light),
                     ("Focus on something far away", small, .regular)]
        }

        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.paragraphSpacing = small * 0.4
        let str = NSMutableAttributedString()
        for (i, (text, size, weight)) in lines.enumerated() {
            str.append(NSAttributedString(string: text + (i < lines.count - 1 ? "\n" : ""), attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight),
                .foregroundColor: textColor,
                .paragraphStyle: style,
                .shadow: shadow,
            ]))
        }
        let width = bounds.width * 0.9
        let box = str.boundingRect(with: NSSize(width: width, height: bounds.height),
                                   options: [.usesLineFragmentOrigin])
        str.draw(with: NSRect(x: (bounds.width - width) / 2, y: (bounds.height - box.height) / 2,
                              width: width, height: box.height),
                 options: [.usesLineFragmentOrigin])
    }
}

final class BreakController {
    private var windows: [NSWindow] = []
    private var views: [BreakView] = []
    private var timer: Timer?
    private(set) var isRunning = false

    func start(seconds: Double, completion: @escaping () -> Void) {
        guard !isRunning else { return }
        isRunning = true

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
            let v = BreakView(frame: NSRect(origin: .zero, size: screen.frame.size))
            v.total = seconds
            w.contentView = v
            w.orderFrontRegardless()
            windows.append(w)
            views.append(v)
        }

        let begin = Date()
        // 30 updates a second keeps the pulse and fades smooth.
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            let elapsed = Date().timeIntervalSince(begin)
            if elapsed >= seconds {
                self.stop()
                completion()
                return
            }
            self.views.forEach { $0.elapsed = elapsed; $0.display() }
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
        isRunning = false
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private let breaker = BreakController()
    private var ticker: Timer?

    private var nextBreak = Date()
    private var pausedRemaining: TimeInterval? = nil   // set while the user has paused
    private var away = false                            // screen locked or Mac asleep

    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let pauseItem = NSMenuItem(title: "Pause", action: #selector(togglePause), keyEquivalent: "p")
    private let loginItem = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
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
        // Developer testing only (not in release builds): --break-now
        if CommandLine.arguments.contains("--break-now") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.startBreak() }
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
        let now = NSMenuItem(title: "Take a Break Now", action: #selector(breakNow), keyEquivalent: "b")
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

        for s in [15, 20, 30, 60] {
            let i = NSMenuItem(title: "\(s) seconds", action: #selector(pickDuration(_:)), keyEquivalent: "")
            i.target = self; i.tag = s
            durationMenu.addItem(i)
        }
        let durationParent = NSMenuItem(title: "Break Length", action: nil, keyEquivalent: "")
        durationParent.submenu = durationMenu
        menu.addItem(durationParent)

        loginItem.target = self
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Eye Rescue", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    func menuWillOpen(_ menu: NSMenu) { refreshMenu() }

    private func refreshMenu() {
        for i in intervalMenu.items { i.state = i.tag == Settings.intervalMinutes ? .on : .off }
        for i in durationMenu.items { i.state = i.tag == Settings.breakSeconds ? .on : .off }
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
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
        if pausedRemaining == nil && !away && !breaker.isRunning && Date() >= nextBreak {
            startBreak()
        }
        updateLabels()
    }

    private func startBreak() {
        breaker.start(seconds: Double(Settings.breakSeconds)) { [weak self] in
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

    @objc private func breakNow() { startBreak() }

    @objc private func restartFromMenu() { restartCountdown(); refreshMenu() }

    @objc private func pickInterval(_ sender: NSMenuItem) {
        Settings.intervalMinutes = sender.tag
        restartCountdown()
        refreshMenu()
    }

    @objc private func pickDuration(_ sender: NSMenuItem) {
        Settings.breakSeconds = sender.tag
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

// Only one copy may run at a time (avoids two menu icons and double overlays).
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

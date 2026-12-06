// Eye Rescue: a tiny menu bar app that reminds you to rest your eyes.
// Every 20 minutes (by default) it slowly dims the screen in and out for 5 seconds,
// then shows a rest countdown for the rest of a 15-second break. Move the mouse to skip.

import AppKit
import ServiceManagement

// MARK: - Settings (saved between launches)

enum Settings {
    private static let d = UserDefaults.standard

    static var intervalMinutes: Int {
        get { let v = d.integer(forKey: "intervalMinutes"); return v > 0 ? v : 20 }
        set { d.set(newValue, forKey: "intervalMinutes") }
    }

    /// Whole break: 2 quick flashes, then a held dim + countdown, 20 s total (the "20-20-20" eye rule).
    static var breakSeconds: Int {
        get { let v = d.integer(forKey: "breakSeconds"); return v > 0 ? v : 20 }
        set { d.set(newValue, forKey: "breakSeconds") }
    }

    static var hasLaunchedBefore: Bool {
        get { d.bool(forKey: "hasLaunchedBefore") }
        set { d.set(newValue, forKey: "hasLaunchedBefore") }
    }
}

// MARK: - The break overlay

/// Timeline of one break:
///   0 s        the rest countdown rises into view and stays for the whole break
///   0 to 0.8 s the screen flashes dark twice (2.5 per second, under the
///              3-per-second seizure guideline)
///   0.8 s      a 3rd flash goes dark and stays as a steady dim
///   to the end countdown continues, then a gentle fade back to normal
/// Moving the mouse at any point ends the break with a quick fade.
enum BreakTimeline {
    static let pulseSeconds = 0.8   // 2 flashes; the 3rd goes dark and stays
    static let pulsePeriod = 0.4   // one flash every 0.4 s (2.5 per second, under the 3-per-second limit)
    static let pulseDeepest = 0.55       // darkest point of each breath
    static let settleSeconds = 0.1   // snap into the dim like a 3rd flash that holds
    static let dimLevel = 0.75           // steady dim behind the countdown
    static let fadeOutSeconds = 0.6      // normal ending
    static let quickFadeSeconds = 0.25   // when you move the mouse
    static let mouseGraceSeconds = 0.75  // ignore the mouse right at the start
    static let mouseThreshold = 12.0     // points the pointer must move
}

final class BreakView: NSView {
    var elapsed: Double = 0
    var total: Double = 15
    var visibility: Double = 1   // 1 = fully shown, 0 = gone (used for fading out)

    override func draw(_ dirtyRect: NSRect) {
        let T = BreakTimeline.self
        let t = elapsed

        // 0 while pulsing, rising to 1 as it settles into the steady dim.
        let settled = min(1, max(0, (t - T.pulseSeconds) / T.settleSeconds))
        // Three crisp dark flashes: dark for the first half of each period.
        let phase = (t / T.pulsePeriod).truncatingRemainder(dividingBy: 1)
        let breath = t < T.pulseSeconds && phase < 0.5 ? 1.0 : 0.0
        let pulseDim = T.pulseDeepest * breath
        let endFade = min(1, max(0, (total - t) / T.fadeOutSeconds))
        let alpha = (pulseDim * (1 - settled) + T.dimLevel * settled) * endFade * visibility

        NSColor(calibratedWhite: 0, alpha: alpha).setFill()
        bounds.fill()

        // Countdown is on screen from the very start (quick fade-in).
        let appear = min(1, t / 0.4)
        let textAlpha = appear * endFade * visibility
        let small = max(20, bounds.height / 30)
        let left = max(1, Int(ceil(total - t)))
        let lines: [(String, CGFloat, NSFont.Weight, Double)] = [
            ("Rest your eyes", small * 1.5, .semibold, 1.0),
            ("\(left)", small * 4.5, .ultraLight, 1.0),
            ("Look at something far away", small, .regular, 0.85),
            ("Move the mouse to skip", small * 0.75, .regular, 0.5),
        ]
        let textShadow = NSShadow()
        textShadow.shadowBlurRadius = 12
        textShadow.shadowOffset = .zero
        textShadow.shadowColor = NSColor(calibratedWhite: 0, alpha: 0.5 * textAlpha)
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.paragraphSpacing = small * 0.5
        let str = NSMutableAttributedString()
        for (i, (text, size, weight, strength)) in lines.enumerated() {
            str.append(NSAttributedString(string: text + (i < lines.count - 1 ? "\n" : ""), attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight),
                .foregroundColor: NSColor(calibratedWhite: 1, alpha: textAlpha * strength),
                .paragraphStyle: style,
                .shadow: textShadow,   // keeps the numbers readable over bright windows
            ]))
        }
        let width = bounds.width * 0.9
        let box = str.boundingRect(with: NSSize(width: width, height: bounds.height),
                                   options: [.usesLineFragmentOrigin])
        // The countdown glides up from below as it appears (ease-out).
        let rise = 1 - pow(1 - min(1, t / 0.6), 3)
        let offset = (1 - rise) * bounds.height * 0.25
        let textRect = NSRect(x: (bounds.width - width) / 2, y: (bounds.height - box.height) / 2 - offset,
                              width: width, height: box.height)
        // Steady dark panel behind the words so they read the same on every pulse.
        let used = str.boundingRect(with: textRect.size, options: [.usesLineFragmentOrigin])
        let pad = small * 1.2
        let panel = NSRect(x: bounds.midX - used.width / 2 - pad, y: textRect.minY - pad,
                           width: used.width + pad * 2, height: textRect.height + pad * 2)
        NSColor(calibratedWhite: 0.08, alpha: 0.85 * textAlpha).setFill()
        NSBezierPath(roundedRect: panel, xRadius: small * 1.2, yRadius: small * 1.2).fill()
        str.draw(with: textRect, options: [.usesLineFragmentOrigin])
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

        let T = BreakTimeline.self
        let begin = Date()
        let startMouse = NSEvent.mouseLocation   // read-only pointer position; needs no permission
        var skippedAt: Date? = nil

        // 30 updates a second keeps the breathing and fades smooth.
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            let now = Date()
            let elapsed = now.timeIntervalSince(begin)

            // Mouse moved? Fade out quickly.
            if skippedAt == nil, elapsed > T.mouseGraceSeconds {
                let m = NSEvent.mouseLocation
                if hypot(m.x - startMouse.x, m.y - startMouse.y) > T.mouseThreshold { skippedAt = now }
            }
            var visibility = 1.0
            if let s = skippedAt {
                visibility = max(0, 1 - now.timeIntervalSince(s) / T.quickFadeSeconds)
            }

            if elapsed >= seconds || visibility <= 0 {
                self.stop()
                completion()
                return
            }
            self.views.forEach { $0.elapsed = elapsed; $0.visibility = visibility; $0.display() }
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

# Eye Rescue 👁

A tiny, free Mac menu bar app that reminds you to rest your eyes.

Every 20 minutes, Eye Rescue gently dims your whole screen and shows a 20-second countdown: **"Rest your eyes. Look at something far away."** When the countdown ends, the screen eases back to normal. Move the mouse at any time and it gets out of your way instantly.

It follows the well-known **20-20-20 rule**: every 20 minutes, look at something about 20 feet away for 20 seconds.

> Eye Rescue is a reminder tool, not a medical device. Follow your eye doctor's advice.

- No flashing, ever: just a smooth dim in and out
- Works on every display, even over full-screen apps and videos
- Never blocks your mouse or keyboard
- No internet access, no tracking, no data collected
- One small, readable source file you can check yourself

---

## Why I built this

My vision started swinging. Some weeks the screen was sharp, other weeks the same screen looked like it had been left out in the rain, and I was back at my optometrist often enough that it stopped feeling like a checkup and started feeling like a subscription.

He didn't blame bad luck. He blamed the screen, or more precisely, my habit of staring at one for hours straight. His fix was the 20-20-20 rule: every 20 minutes, look at something about 20 feet away for 20 seconds.

The rule is easy. Remembering it is the hard part. Nobody deep in a task checks the clock to see whether it's time to go look at a wall. So I vibe-coded a reminder that doesn't ask. Every 20 minutes the screen dims, a countdown appears, and for 20 seconds the most interesting thing in the room is whatever's on the far side of it.

It took one evening, one Swift file, and more opinions about fade timing than I knew I had.

Doctor's orders, automated.

---

## Contents

- [Why I built this](#why-i-built-this)
- [Install](#install-about-2-minutes)
- [Using it](#using-it)
- [Security and privacy](#security-and-privacy)
- [How it was built](#how-it-was-built)
- [Build it yourself](#build-it-yourself)
- [Uninstall](#uninstall)
- [License](#license)

---

## Install (about 2 minutes)

Requires macOS 13 (Ventura) or later. Works on both Apple Silicon and Intel Macs.

1. Download **EyeRescue.zip** from the [latest release](../../releases/latest) and double-click it to unzip.
2. Drag **Eye Rescue** into your **Applications** folder.
3. Double-click **Eye Rescue**. macOS will warn that it can't verify the developer, because the app isn't from the App Store. Click **Done**. Do *not* move it to the Trash.
4. Open **System Settings → Privacy & Security**, scroll down to the Security section, and click **Open Anyway** next to "Eye Rescue was blocked". Enter your Mac password if asked, then click **Open**.
5. Eye Rescue asks once whether it should start automatically when you log in. Pick whichever you like.

You only need steps 3 and 4 the first time.

**Why the warning?** Apple shows it for any app that isn't notarized through a paid Apple Developer account. Eye Rescue is free and open source, so instead of paying for Apple's stamp, every download is built in public from this exact source code (see [Verifiable downloads](#verifiable-downloads)). If you'd rather not click "Open Anyway", you can [build it yourself](#build-it-yourself) in one command.

### Optional: check your download

Each release includes a checksum file. In Terminal, run:

```sh
shasum -a 256 ~/Downloads/EyeRescue.zip
```

The long code it prints should match the one in `EyeRescue.zip.sha256` on the release page. If it does, your file is exactly what GitHub built.

---

## Using it

Look for the **eye icon with the minutes left** (for example `👁 17m`) near the top right of your screen, in the menu bar. Click it for:

| Menu item | What it does |
|---|---|
| Pause / Resume | Stop reminders for a while (the icon changes to a crossed-out eye) |
| Take a Break Now | Start a break right away, which is also a good way to preview it |
| Restart Countdown | Start a fresh interval from now |
| Remind Me Every | 10, 15, 20, 25, 30, 45 or 60 minutes (default 20) |
| Break Length | 15, 20, 30 or 60 seconds (default 20) |
| Open at Login | Start Eye Rescue automatically when you log in |
| Quit Eye Rescue | Stop the app |

**What a break looks like.** The screen dims smoothly in under half a second, the countdown slides up into the middle of the screen, and when it reaches zero the screen eases back to normal. There is no flashing or flickering, so it's comfortable for sensitive eyes and safe for people with photosensitivity.

**Skipping a break.** Just move the mouse. The dim fades away in a fraction of a second and the next break is scheduled as usual.

**Stepping away.** When you lock your screen or your Mac goes to sleep, you're already resting your eyes, so the countdown starts fresh when you come back.

**Can't see the eye icon?** A crowded menu bar can hide icons. Check **System Settings → Menu Bar**, or quit a few other menu bar apps.

Your settings are remembered between restarts.

---

## Security and privacy

Eye Rescue is built to be the kind of app you never have to worry about. Here's what protects you, and how you can check each point yourself.

### Locked down by macOS itself

- **App Sandbox, with no extra permissions.** Apple's sandbox is the same protection App Store apps use. Eye Rescue asks for nothing beyond it, so macOS itself blocks it from the internet, your files, camera, microphone, contacts, calendar, location and other apps. This isn't just a promise in the code; the operating system enforces it.
- **Hardened Runtime.** Another Apple protection that stops other code from being injected into the app while it runs.
- **No special permissions, ever.** Eye Rescue does not need Accessibility, Screen Recording, Input Monitoring or Full Disk Access. If anything asks for those in its name, deny it.

You can confirm the sandbox and its (lack of) permissions in Terminal:

```sh
codesign -d --entitlements - "/Applications/Eye Rescue.app"
```

The only entitlement listed is `com.apple.security.app-sandbox`.

### What it does and doesn't touch

| | |
|---|---|
| Internet | None. There is no networking code, and the sandbox blocks it anyway. |
| Your data | Nothing is collected, sent, or logged. No analytics, no crash reporting. |
| What it saves | Only your own settings (reminder interval, break length), inside its sandbox. |
| Mouse | Reads only the pointer's *position* during a break, to know when to fade away. It never sees clicks or keystrokes. |
| Your screen | Draws a see-through dark layer on top. It can't see or capture what's underneath. |
| Input | The dim layer ignores all clicks and typing, so it can never trap you or block your work. |
| Login | Only starts at login if you say yes. Turn it off any time from its menu or in System Settings → General → Login Items. |

### Verifiable downloads

Release downloads are built by **GitHub Actions** on GitHub's own Mac machines, directly from the tagged source code in this repository (see [`.github/workflows/release.yml`](.github/workflows/release.yml)). Nobody builds them by hand on a personal computer. Each release has a SHA-256 checksum next to it so you can confirm your download wasn't altered.

### Easy to audit

The entire app is a single Swift file, [`Sources/main.swift`](Sources/main.swift), using only Apple's built-in frameworks. There are **no third-party libraries or dependencies**, so there's nothing hidden to trust.

Found a problem? See [SECURITY.md](SECURITY.md) for how to report it.

---

## How it was built

Eye Rescue is a native macOS app written in **Swift** with Apple's **AppKit** framework. There's no Electron and no web view, so it's small, fast and light on battery.

**The pieces:**

- **Menu bar item** (`NSStatusItem`): the eye icon and its menu, with a live minutes-left count that updates every second.
- **Timer**: counts down to the next break. It pauses when you choose Pause, and restarts when your Mac wakes from sleep or you unlock the screen (it listens for macOS's sleep, wake, lock and unlock notifications).
- **The dim overlay**: one borderless, see-through window per display, placed at the highest window level macOS allows (the "shielding" level), so it appears above everything, including full-screen apps and the menu bar. It's set to ignore all mouse and keyboard input, so it can never block you.
- **Animation**: the overlay redraws 30 times a second. The dim and the countdown text use a smooth ease-in-out curve, so changes in brightness are gradual rather than sudden.
- **Mouse skip**: during a break, the app compares the pointer position to where it started. If it moves more than a few points, the overlay fades out quickly.
- **Settings**: saved with `UserDefaults` inside the app's sandbox.
- **Launch at login**: uses Apple's modern `SMAppService` API, and only after you agree.
- **One copy at a time**: if Eye Rescue is already running, a second copy quits immediately, so you never get two icons or double breaks.

**The build** ([`build.sh`](build.sh)) compiles the Swift file twice, once for Apple Silicon and once for Intel, joins them into one universal app, and signs it with the sandbox and hardened runtime turned on. Xcode itself isn't required, only Apple's command-line developer tools.

**Design process.** The look of the break went through many rounds of real use. Early versions flashed the screen, but flashing turned out to be harsh on the eyes and a risk for anyone sensitive to flashing light. The final design uses a calm, quick fade to dim with a clear countdown.

Eye Rescue was developed with the help of Claude Code, Anthropic's AI coding assistant, and every change was reviewed, built and tested on a real Mac.

---

## Build it yourself

You'll need macOS 13 or later and Apple's command-line developer tools. If you don't have them, Terminal will offer to install them when you run the first command below, or you can run `xcode-select --install`.

```sh
git clone https://github.com/clzd/eye-rescue.git
cd eye-rescue
./build.sh
open "build/Eye Rescue.app"
```

To install your build, drag `build/Eye Rescue.app` into your Applications folder. Apps you build yourself don't trigger the "unverified developer" warning.

---

## Uninstall

1. Click the eye icon → **Quit Eye Rescue**.
2. Drag **Eye Rescue** from your Applications folder to the Trash.
3. Optional: if you turned on Open at Login, check System Settings → General → Login Items and remove any leftover Eye Rescue entry.

---

## License

[MIT](LICENSE): free to use, change and share.

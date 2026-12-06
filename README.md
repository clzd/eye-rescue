# Eye Rescue 👁

A tiny, free Mac menu bar app that reminds you to rest your eyes. Every 20 minutes it slowly dims your whole screen in and out (every display, even over full-screen apps) for 5 seconds, then shows a rest countdown for the rest of a 15-second break, so you stop and focus on something far away. Move the mouse and it fades away right away.

It never blocks your mouse or keyboard, has no internet access, and collects nothing. See [SECURITY.md](SECURITY.md).

> Eye Rescue is a reminder tool, not a medical device. Follow your eye doctor's advice.

## Install (about 2 minutes)

1. Download **EyeRescue.zip** from the [latest release](../../releases/latest) and double-click it to unzip.
2. Drag **Eye Rescue** into your **Applications** folder.
3. Double-click **Eye Rescue**. macOS will say it can't verify the app (it isn't from the App Store). Click **Done**.
4. Open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to "Eye Rescue". Enter your password if asked, then click **Open**.
5. Choose whether it should start automatically when you log in.

You only do steps 3 and 4 once.

**Optional: check your download.** In Terminal, run `shasum -a 256 ~/Downloads/EyeRescue.zip` and compare the result with the `EyeRescue.zip.sha256` file on the release page.

## Using it

Look for the **eye icon with minutes left** (for example `👁 17m`) at the top right of your screen. Click it for:

| Menu item | What it does |
|---|---|
| Pause / Resume | Stop reminders for a while (the icon shows a crossed-out eye) |
| Take a Break Now | Start a break right away (also a good way to preview it) |
| Restart Countdown | Start a fresh interval |
| Remind Me Every | 10 to 60 minutes (default 20) |
| Break Length | 15 to 60 seconds (default 15) |
| Open at Login | Start automatically when you log in |

When you lock your screen or your Mac sleeps, the countdown starts over when you come back, since you were already away.

**Seizure-friendly by design.** There is no flashing and nothing ever gets brighter than your screen already is. The pulse is a slow dim-and-return (one every 2.5 seconds, far below the three-per-second limit in accessibility guidelines), and every change fades smoothly.

**Need to skip a break?** Just move the mouse. The countdown fades out in a quarter of a second and the next break is scheduled as usual. Eye Rescue only reads where the pointer is; it never sees clicks or typing and needs no special permission for this.

**Can't see the eye icon?** A crowded menu bar can hide it. Check System Settings → Menu Bar, or quit a few other menu bar apps.

**Uninstall:** click the eye → Quit Eye Rescue, then drag Eye Rescue from Applications to the Trash.

## Build it yourself

Needs macOS 13 or later and Xcode (or the Command Line Tools: `xcode-select --install`).

```sh
git clone <this repo>
cd EyeRescue
./build.sh
open "build/Eye Rescue.app"
```

The whole app is [`Sources/main.swift`](Sources/main.swift).

## License

MIT

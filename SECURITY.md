# Security

Eye Rescue is deliberately tiny (one Swift file, about 350 lines) so anyone can read all of it.

## What it can and can't do

- **Runs in Apple's App Sandbox with no extra permissions.** macOS itself blocks it from the internet, your files, camera, microphone, contacts, and location. You can confirm with:
  `codesign -d --entitlements - "/Applications/Eye Rescue.app"`
  (the only entitlement listed is `com.apple.security.app-sandbox`).
- **No network code, no analytics, no data collection.** The only things it saves are your own settings (interval, flash length, gentle mode) in its sandbox.
- **Needs no special macOS permissions** (no Accessibility, Screen Recording, or Full Disk Access). If anything ever asks for those in its name, don't allow it.
- **Login item only with your consent.** It asks once on first launch, and you can turn it off from its menu or in System Settings → General → Login Items.
- **Never blocks input.** The flash window ignores the mouse and keyboard and disappears on its own.
- **Hardened runtime** is enabled on every build.

## Downloads

Release downloads are built by GitHub Actions from the tagged source (see `.github/workflows/release.yml`), with a SHA-256 checksum next to each zip. The app is not notarized by Apple, so macOS asks you to approve it once (see the README). If you'd rather not, build it yourself with `./build.sh`.

## Reporting a problem

Please open a GitHub issue, or use "Report a vulnerability" on the repository's Security tab for anything sensitive.

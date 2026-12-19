<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Lagless app icon">
</p>

<h1 align="center">Lagless</h1>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-13%2B-black" alt="macOS 13+">
  <img src="https://img.shields.io/badge/Apple%20Silicon%20%2B%20Intel-universal-blue" alt="Universal">
  <img src="https://img.shields.io/badge/one%20file-~250%20lines%20of%20Swift-orange" alt="One Swift file">
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT">
</p>

**One click in the menu bar for lag-free Wi-Fi gaming on a Mac.** Lagless switches
off the hidden AirDrop radio links that make your ping spike every second, keeps
them off while you play, and puts them back the moment you are done.

## Why Lagless

**Your Mac's Wi-Fi is quietly doing two jobs.** Every second or so macOS hops the
Wi-Fi radio off your network to listen for nearby Apple devices — that is how
AirDrop, Handoff, Universal Control, Sidecar and Continuity Camera find each other.
For a web page you never notice. For **GeForce NOW, Moonlight, Steam Link, Parsec,
Xbox Cloud Gaming or an online shooter**, it shows up as:

- ping spikes of 50–100 ms that come back on a steady rhythm,
- stutter and "poor connection" warnings in game streaming,
- dropped frames that disappear when you plug in an Ethernet cable.

The usual fix is a Terminal command (`sudo ifconfig awdl0 down`) — but macOS turns
the link back on by itself within minutes, and you have to remember to undo it
before AirDrop works again. Lagless does all of that for you:

- **Click the controller** in the menu bar → gaming mode on. The icon turns into a
  green pill so you can see it at a glance.
- **macOS switches the links back on?** Lagless notices within two seconds and
  switches them off again (the menu counts how often it had to).
- **Click again, or quit** → AirDrop, Handoff and Sidecar come straight back.
  Lagless never leaves them broken behind you.

It turns off **both** links: `awdl0` (AirDrop, Handoff, Universal Control) and
`llw0`, the newer low-latency link used by Sidecar and Continuity Camera, which
most guides forget.

## Quick start

1. **Download** `Lagless-1.0.0.dmg` from the
   [latest release](https://github.com/androszr/lagless/releases), open it and drag
   **Lagless** into Applications.
2. **First open.** Lagless is free and not notarised by Apple, so macOS refuses the
   first open. Open **System Settings → Privacy & Security**, scroll down and press
   **Open Anyway**. (Or run `xattr -dr com.apple.quarantine /Applications/Lagless.app`.)
3. **Click the controller** in the menu bar. The first time, macOS asks for your
   admin password once (see *What it is allowed to do* below). That's it.

**Right-click** the icon for the menu: the current state, **Launch at Login** and
**Quit**.

## What it is allowed to do

Switching a network interface needs root, and a menu-bar app should not run as
root. So the first click installs one small rule, `/etc/sudoers.d/lagless`, which
lets your user run exactly these four commands without a password — and nothing
else:

```
/sbin/ifconfig awdl0 down    /sbin/ifconfig awdl0 up
/sbin/ifconfig llw0 down     /sbin/ifconfig llw0 up
```

The rule is checked with `visudo` before it is installed, so it can never break
`sudo`. Lagless has no network access, no analytics, no updater and no background
helper: it is one Swift file you can read in five minutes ([`main.swift`](main.swift)).

## Uninstall

1. Right-click the icon → **Quit** (this turns the links back on).
2. Drag **Lagless** from Applications to the Bin.
3. Remove the permission rule: `sudo rm /etc/sudoers.d/lagless`

## Build from source

Needs the Xcode command-line tools (`xcode-select --install`).

```bash
git clone https://github.com/androszr/lagless.git && cd lagless
./build.sh            # build/Lagless.app (universal)
./build.sh --dmg      # …plus build/Lagless-1.0.0.dmg
./build.sh --install  # …and copy it to /Applications
```

No Xcode project, no dependencies: `swiftc`, `lipo`, `iconutil`, `hdiutil`.

## Good to know

- **While gaming mode is on, AirDrop, Handoff, Universal Control, Sidecar and
  Continuity Camera don't work.** That is the point — turn it off when you need them.
- Wired Ethernet doesn't need Lagless; this is for Wi-Fi.
- Tested on macOS 13 and later, Apple Silicon and Intel.
- Similar tools worth a look: [AWDLControl](https://github.com/james-howard/AWDLControl)
  (switches automatically) and [stop-stutter](https://github.com/burakgon/stop-stutter)
  (detects streaming apps). Lagless is the one-click, one-file version.

## Made with Dark Army

Lagless was built and published by coding agents running under
[Dark Army](https://github.com/androszr/dark-army), a mission-control board for
Claude Code, Codex and Grok sessions on a Mac.

## License

MIT — see [LICENSE](LICENSE).

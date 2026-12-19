// Lagless — a menu bar switch for lag-free Wi-Fi gaming and game streaming on a Mac.
//
// Gaming mode turns off the two hidden peer-to-peer Wi-Fi links macOS keeps running,
// which pull the radio off your network every second or so and cause ping spikes:
//   awdl0 — Apple Wireless Direct Link (AirDrop, Handoff, Universal Control)
//   llw0  — low-latency WLAN (Sidecar, Continuity Camera)
// macOS switches them back on by itself; while gaming mode is on, Lagless switches them
// off again within two seconds. Turning gaming mode off, or quitting, brings them back.
//
// Privileges: the first click installs /etc/sudoers.d/lagless (one admin password
// prompt), which allows ONLY `/sbin/ifconfig awdl0|llw0 down|up` without a password.

import AppKit
import Darwin
import ServiceManagement

let ifconfigPath = "/sbin/ifconfig"
let sudoersPath = "/etc/sudoers.d/lagless"
let managedInterfaces = ["awdl0", "llw0"]

/// Bump when the sudoers rule's command list changes, so an older rule is replaced.
let ruleVersion = 1
let ruleVersionKey = "installedRuleVersion"

// MARK: - Interfaces

/// UP state of each managed interface that exists on this Mac.
func interfaceStates() -> [String: Bool] {
    var ifap: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&ifap) == 0, let first = ifap else { return [:] }
    defer { freeifaddrs(ifap) }
    var states: [String: Bool] = [:]
    for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
        let name = String(cString: ptr.pointee.ifa_name)
        if managedInterfaces.contains(name) {
            states[name] = (states[name] ?? false) || (Int32(ptr.pointee.ifa_flags) & IFF_UP) != 0
        }
    }
    return states
}

/// true if any managed interface is up, false if all are down, nil if none exist.
func linksUp() -> Bool? {
    let s = interfaceStates()
    return s.isEmpty ? nil : s.values.contains(true)
}

/// Sets every present managed interface up or down, touching only those in the wrong state.
func setLinks(up: Bool) -> Bool {
    var ok = true
    for (name, isUp) in interfaceStates() where isUp != up {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        p.arguments = ["-n", ifconfigPath, name, up ? "up" : "down"]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run(); p.waitUntilExit() } catch { ok = false; continue }
        if p.terminationStatus != 0 { ok = false }
    }
    return ok
}

// MARK: - The one-time permission

/// `sudo -n -l` can't answer this (it succeeds for any admin even when a password would still
/// be needed), so we check the rule file exists and that we wrote the current version of it.
func ruleInstalled() -> Bool {
    FileManager.default.fileExists(atPath: sudoersPath)
        && UserDefaults.standard.integer(forKey: ruleVersionKey) >= ruleVersion
}

/// Installs the narrow sudoers rule through the standard macOS admin password dialog.
func installRule() -> Bool {
    let user = NSUserName()
    guard user.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil else { return false }
    let cmds = managedInterfaces.flatMap { ["\(ifconfigPath) \($0) down", "\(ifconfigPath) \($0) up"] }
    let rule = "\(user) ALL=(root) NOPASSWD: " + cmds.joined(separator: ", ")
    // Validate with visudo before installing, so a bad rule can never break sudo.
    let sh = "f=$(/usr/bin/mktemp) && echo '\(rule)' > \"$f\" && /usr/sbin/visudo -cf \"$f\" && " +
             "/usr/bin/install -o root -g wheel -m 0440 \"$f\" \(sudoersPath); r=$?; /bin/rm -f \"$f\"; exit $r"
    let escaped = sh.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    let script = NSAppleScript(source: "do shell script \"\(escaped)\" with administrator privileges " +
        "with prompt \"Lagless needs a one-time permission to switch AirDrop's Wi-Fi links off and on.\"")
    var err: NSDictionary?
    script?.executeAndReturnError(&err)
    guard err == nil else { return false }
    UserDefaults.standard.set(ruleVersion, forKey: ruleVersionKey)
    return true
}

// MARK: - Menu bar

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let menu = NSMenu()
    var gamingMode = false      // true = we keep the links down
    var knockDowns = 0          // times macOS brought them back and we switched them off again
    var shownGaming: Bool?      // what the icon currently shows

    func applicationDidFinishLaunching(_ n: Notification) {
        menu.delegate = self
        // Left click toggles; right click (or Control-click) opens the menu.
        if let b = statusItem.button {
            b.target = self
            b.action = #selector(statusClicked)
            b.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in self?.tick() }
        // Links already down at launch means a previous run left gaming mode on: resume it.
        if linksUp() == false, ruleInstalled() { gamingMode = true }
        refreshIcon()
    }

    func applicationWillTerminate(_ n: Notification) {
        if gamingMode { _ = setLinks(up: true) }   // never leave AirDrop/Handoff broken after quit
    }

    func tick() {
        if gamingMode, linksUp() == true, setLinks(up: false) { knockDowns += 1 }
        refreshIcon()
    }

    @objc func statusClicked() {
        let ev = NSApp.currentEvent
        if ev?.type == .rightMouseUp || ev?.modifierFlags.contains(.control) == true {
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
        } else {
            toggle()
        }
    }

    func menuDidClose(_ menu: NSMenu) {
        statusItem.menu = nil   // restore one-click toggling
    }

    /// The icon shows the links' real state, whoever switched them.
    func refreshIcon() {
        let gaming = linksUp() == false
        guard gaming != shownGaming else { return }
        shownGaming = gaming
        statusItem.button?.image = gaming ? gamingIcon() : normalIcon()
        statusItem.button?.toolTip = gaming
            ? "Gaming mode ON — AirDrop links off\nClick: turn off · Right-click: menu"
            : "Gaming mode off\nClick: turn on · Right-click: menu"
    }

    /// Normal: plain outline controller, monochrome like other menu bar icons.
    func normalIcon() -> NSImage? {
        let img = NSImage(systemSymbolName: "gamecontroller", accessibilityDescription: "Gaming mode off")?
            .withSymbolConfiguration(.init(pointSize: 15, weight: .regular))
        img?.isTemplate = true
        return img
    }

    /// Gaming mode: white filled controller on a green pill — unmistakable at a glance.
    func gamingIcon() -> NSImage {
        let img = NSImage(size: NSSize(width: 30, height: 20), flipped: false) { rect in
            NSColor(red: 0.16, green: 0.75, blue: 0.33, alpha: 1).setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 1), xRadius: 6, yRadius: 6).fill()
            let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
                .applying(.init(paletteColors: [.white]))
            if let sym = NSImage(systemSymbolName: "gamecontroller.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(cfg) {
                let s = sym.size
                sym.draw(in: NSRect(x: (rect.width - s.width) / 2, y: (rect.height - s.height) / 2,
                                    width: s.width, height: s.height))
            }
            return true
        }
        img.accessibilityDescription = "Gaming mode on"
        return img
    }

    /// Rebuilt each time it opens, so the state line is current.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        @discardableResult
        func add(_ title: String, _ action: Selector? = nil, key: String = "") -> NSMenuItem {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            item.target = self
            item.isEnabled = action != nil
            return item
        }
        let up = linksUp()
        switch up {
        case .some(true): add("AirDrop links on (AirDrop, Handoff, Sidecar work)")
        case .some(false): add("AirDrop links off — gaming mode")
        case .none: add("No AirDrop links found on this Mac")
        }
        if gamingMode && knockDowns > 0 {
            add("macOS switched them back on \(knockDowns)× — switched off again")
        }
        menu.addItem(.separator())
        add(up == false ? "Turn gaming mode off" : "Turn gaming mode on", #selector(toggle))
        add("Launch at Login", #selector(toggleLogin)).state =
            SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(.separator())
        add(gamingMode ? "Quit (turns AirDrop links back on)" : "Quit", #selector(quit), key: "q")
    }

    @objc func toggle() {
        if !ruleInstalled() && !installRule() {
            alert("Permission not granted", "Lagless can't switch the links without the one-time permission.")
            return
        }
        if gamingMode || linksUp() == false {
            gamingMode = false
            if !setLinks(up: true) { alert("Couldn't turn the links back on", "Try: sudo ifconfig awdl0 up") }
        } else {
            gamingMode = true
            knockDowns = 0
            if !setLinks(up: false) {
                gamingMode = false
                alert("Couldn't turn the links off", "Try: sudo ifconfig awdl0 down")
            }
        }
        refreshIcon()
    }

    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            alert("Launch at Login failed", error.localizedDescription)
        }
    }

    @objc func quit() { NSApp.terminate(nil) }

    func alert(_ title: String, _ text: String) {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.runModal()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

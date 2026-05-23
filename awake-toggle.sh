#!/bin/bash
# AwakeToggle — macOS menu bar app to toggle sleep on/off
# Usage: ./awake-toggle.sh install   — build, install, and launch
#        ./awake-toggle.sh uninstall — kill, remove app, remove sudoers rule

set -e

APP_DIR="/Applications/AwakeToggle.app"
SUDOERS_FILE="/etc/sudoers.d/awake-toggle"
BUNDLE_ID="com.amyassin.AwakeToggle"

# ── Swift source (embedded) ──────────────────────────────────────────
read -r -d '' SWIFT_SRC << 'SWIFTEOF' || true
import Cocoa

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var isAwake = false
    var caffeinateProcess: Process?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.behavior = .removalAllowed
        checkCurrentState()
        updateIcon()

        if let button = statusItem.button {
            button.action = #selector(handleClick(_:))
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Kill caffeinate; pmset disablesleep state persists so next launch
        // auto-detects it and resumes caffeinate automatically.
        caffeinateProcess?.terminate()
    }

    func checkCurrentState() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        task.arguments = ["-g"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        try? task.run()
        task.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: data, encoding: .utf8) ?? ""
        for line in output.components(separatedBy: "\n") {
            if line.contains("SleepDisabled") && line.contains("1") {
                isAwake = true
                startCaffeinate()
                return
            }
        }
        isAwake = false
    }

    func startCaffeinate() {
        guard caffeinateProcess == nil else { return }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
        task.arguments = ["-d", "-i"]
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        if (try? task.run()) != nil {
            caffeinateProcess = task
        }
    }

    @objc func handleClick(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent!
        if event.type == .rightMouseUp {
            showMenu()
        } else {
            toggleAwake()
        }
    }

    func showMenu() {
        let menu = NSMenu()
        let stateText = isAwake ? "Status: AWAKE (sleep disabled)" : "Status: Normal (sleep allowed)"
        let stateItem = NSMenuItem(title: stateText, action: nil, keyEquivalent: "")
        stateItem.isEnabled = false
        menu.addItem(stateItem)
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        DispatchQueue.main.async { self.statusItem.menu = nil }
    }

    func toggleAwake() {
        let newValue = isAwake ? "0" : "1"

        // Try sudo -n first: succeeds instantly if a NOPASSWD sudoers rule is
        // in place (personal laptop). -n means non-interactive — fails
        // immediately rather than prompting, so no hang in a GUI process.
        let sudo = Process()
        sudo.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        sudo.arguments = ["-n", "/usr/bin/pmset", "-a", "disablesleep", newValue]
        sudo.standardOutput = FileHandle.nullDevice
        sudo.standardError = FileHandle.nullDevice
        try? sudo.run()
        sudo.waitUntilExit()

        if sudo.terminationStatus != 0 {
            // No NOPASSWD rule (e.g. work laptop with MDM). Fall back to
            // osascript which pops the native macOS auth dialog.
            let script = "do shell script \"/usr/bin/pmset -a disablesleep \(newValue)\" with administrator privileges"
            let auth = Process()
            auth.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            auth.arguments = ["-e", script]
            auth.standardOutput = FileHandle.nullDevice
            auth.standardError = FileHandle.nullDevice
            try? auth.run()
            auth.waitUntilExit()
            guard auth.terminationStatus == 0 else { return } // user cancelled or auth failed
        }

        if isAwake {
            caffeinateProcess?.terminate()
            caffeinateProcess = nil
            isAwake = false
        } else {
            startCaffeinate()
            isAwake = true
        }
        updateIcon()
    }

    func updateIcon() {
        guard let button = statusItem.button else { return }

        if #available(macOS 14.0, *) {
            if isAwake {
                let config = NSImage.SymbolConfiguration(paletteColors: [.systemOrange])
                if let img = NSImage(systemSymbolName: "sun.max.fill", accessibilityDescription: "Awake")?.withSymbolConfiguration(config) {
                    button.image = img
                }
            } else {
                let config = NSImage.SymbolConfiguration(paletteColors: [.systemGray])
                if let img = NSImage(systemSymbolName: "moon.zzz.fill", accessibilityDescription: "Sleep OK")?.withSymbolConfiguration(config) {
                    button.image = img
                }
            }
        } else {
            if isAwake {
                if let img = NSImage(systemSymbolName: "sun.max.fill", accessibilityDescription: "Awake") {
                    button.image = img
                }
                button.contentTintColor = .systemOrange
            } else {
                if let img = NSImage(systemSymbolName: "moon.zzz.fill", accessibilityDescription: "Sleep OK") {
                    button.image = img
                }
                button.contentTintColor = .systemGray
            }
        }

        button.toolTip = isAwake ? "Sleep DISABLED (click to allow sleep)" : "Sleep allowed (click to force awake)"
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
SWIFTEOF

# ── Info.plist (embedded) ────────────────────────────────────────────
read -r -d '' INFO_PLIST << 'PLISTEOF' || true
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key>
    <string>com.amyassin.AwakeToggle</string>
    <key>CFBundleName</key>
    <string>AwakeToggle</string>
    <key>CFBundleExecutable</key>
    <string>AwakeToggle</string>
    <key>CFBundleVersion</key>
    <string>1.5</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>LSUIElement</key>
    <true/>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
</dict>
</plist>
PLISTEOF

# ── Install ──────────────────────────────────────────────────────────
install() {
    echo "==> Installing AwakeToggle..."

    # Kill if already running
    pkill -f "AwakeToggle.app" 2>/dev/null || true
    sleep 0.5

    # Create app bundle
    mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
    echo "$INFO_PLIST" > "$APP_DIR/Contents/Info.plist"

    # Compile Swift
    TMPFILE=$(mktemp /tmp/AwakeToggle.XXXXXX.swift)
    echo "$SWIFT_SRC" > "$TMPFILE"
    echo "==> Compiling..."
    xcrun --sdk macosx swiftc -O -o "$APP_DIR/Contents/MacOS/AwakeToggle" "$TMPFILE" -framework Cocoa
    rm -f "$TMPFILE"

    # Generate app icon
    echo "==> Generating app icon..."
    ICON_SWIFT=$(mktemp /tmp/AwakeIcon.XXXXXX.swift)
    cat << 'ICONEOF' > "$ICON_SWIFT"
import Cocoa
let iconsetPath = "/tmp/AwakeToggle.iconset"
let fm = FileManager.default
try? fm.removeItem(atPath: iconsetPath)
try! fm.createDirectory(atPath: iconsetPath, withIntermediateDirectories: true)
let sizes: [(String, CGFloat)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024)
]
for (name, size) in sizes {
    let img = NSImage(size: NSSize(width: size, height: size))
    img.lockFocus()
    let bgRect = NSRect(x: size * 0.05, y: size * 0.05, width: size * 0.9, height: size * 0.9)
    NSColor(red: 1.0, green: 0.6, blue: 0.0, alpha: 1.0).setFill()
    NSBezierPath(ovalIn: bgRect).fill()
    let symbolConfig = NSImage.SymbolConfiguration(pointSize: size * 0.6, weight: .regular)
    if let symbol = NSImage(systemSymbolName: "sun.max.fill", accessibilityDescription: nil)?.withSymbolConfiguration(symbolConfig) {
        let r = NSRect(x: (size - symbol.size.width) / 2, y: (size - symbol.size.height) / 2, width: symbol.size.width, height: symbol.size.height)
        NSColor.white.set()
        symbol.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1.0)
    }
    img.unlockFocus()
    let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(iconsetPath)/\(name).png"))
}
ICONEOF
    xcrun --sdk macosx swiftc -O -o /tmp/AwakeIcon "$ICON_SWIFT" -framework Cocoa && /tmp/AwakeIcon
    iconutil -c icns /tmp/AwakeToggle.iconset -o "$APP_DIR/Contents/Resources/AppIcon.icns"
    rm -rf "$ICON_SWIFT" /tmp/AwakeIcon /tmp/AwakeToggle.iconset

    # Sudoers rule — allows passwordless toggle on machines where MDM
    # hasn't removed it. The app falls back to an osascript auth dialog
    # automatically if this file isn't present or isn't effective.
    echo "==> Setting up sudoers rule (needs sudo)..."
    # Use stat /dev/console to get the real logged-in user — $(whoami) returns
    # "root" if the script is invoked via sudo, breaking the sudoers rule.
    REAL_USER=$(stat -f%Su /dev/console)
    echo "$REAL_USER ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1" \
        | sudo tee "$SUDOERS_FILE" > /dev/null
    sudo chmod 440 "$SUDOERS_FILE"

    # Launch
    open "$APP_DIR"

    echo "==> Done! AwakeToggle is running in your menu bar."
    echo "    To start at login: System Settings > General > Login Items > add AwakeToggle"
}

# ── Uninstall ────────────────────────────────────────────────────────
uninstall() {
    echo "==> Uninstalling AwakeToggle..."

    # Kill app (also terminates caffeinate child process)
    pkill -f "AwakeToggle.app" 2>/dev/null || true

    # Re-enable sleep in case disablesleep was left on
    sudo /usr/bin/pmset -a disablesleep 0 2>/dev/null || true

    # Remove app
    rm -rf "$APP_DIR"
    echo "    Removed $APP_DIR"

    # Remove sudoers rule if present
    if [ -f "$SUDOERS_FILE" ]; then
        sudo rm -f "$SUDOERS_FILE"
        echo "    Removed $SUDOERS_FILE"
    fi

    echo "==> Done! AwakeToggle fully removed."
    echo "    If you added it to Login Items, remove it manually in System Settings."
}

# ── Main ─────────────────────────────────────────────────────────────
case "${1:-}" in
    install)   install ;;
    uninstall) uninstall ;;
    *)
        echo "Usage: $0 {install|uninstall}"
        exit 1
        ;;
esac

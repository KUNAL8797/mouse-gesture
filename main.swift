import Cocoa
import SwiftUI
import ApplicationServices

// MARK: - Lightweight Preferences

enum TriggerButton: String, CaseIterable, Identifiable {
    case both = "Right & Middle Click"
    case right = "Right Click Only"
    case middle = "Middle Click Only"
    var id: String { rawValue }
}

enum TriggerTiming: String, CaseIterable, Identifiable {
    case instant = "Instant (Mid-Drag)"
    case onRelease = "On Release (Mouse Up)"
    var id: String { rawValue }
}

enum GestureAction: String, CaseIterable, Identifiable {
    case disabled = "Disabled"
    case prevSpace = "Previous Space (⌃←)"
    case nextSpace = "Next Space (⌃→)"
    case missionControl = "Mission Control (⌃↑)"
    case appExpose = "App Exposé (⌃↓)"
    case back = "Back (⌘[)"
    case forward = "Forward (⌘])"
    case minimize = "Minimize Window (⌘M)"
    case closeTab = "Close Tab (⌘W)"
    var id: String { rawValue }

    func perform() {
        switch self {
        case .disabled:
            break
        case .prevSpace:
            sendKey(123, flags: [.maskControl, .maskSecondaryFn])
        case .nextSpace:
            sendKey(124, flags: [.maskControl, .maskSecondaryFn])
        case .missionControl:
            sendKey(126, flags: [.maskControl, .maskSecondaryFn])
        case .appExpose:
            sendKey(125, flags: [.maskControl, .maskSecondaryFn])
        case .back:
            sendKey(33, flags: .maskCommand)
        case .forward:
            sendKey(30, flags: .maskCommand)
        case .minimize:
            sendKey(46, flags: .maskCommand)
        case .closeTab:
            sendKey(13, flags: .maskCommand)
        }
    }

    private func sendKey(_ keyCode: CGKeyCode, flags: CGEventFlags) {
        let src = CGEventSource(stateID: .hidSystemState)
        if let down = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: true),
           let up = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false) {
            down.flags = flags
            up.flags = flags
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        }
    }
}

final class GestureConfig: ObservableObject {
    static let shared = GestureConfig()
    private let defaults = UserDefaults.standard

    @Published var isEnabled: Bool {
        didSet { defaults.set(isEnabled, forKey: "enabled") }
    }
    @Published var triggerButton: TriggerButton {
        didSet { defaults.set(triggerButton.rawValue, forKey: "triggerButton") }
    }
    @Published var triggerTiming: TriggerTiming {
        didSet { defaults.set(triggerTiming.rawValue, forKey: "triggerTiming") }
    }
    @Published var minDistance: Double {
        didSet { defaults.set(minDistance, forKey: "minDistance") }
    }
    @Published var leftAction: GestureAction {
        didSet { defaults.set(leftAction.rawValue, forKey: "action_left") }
    }
    @Published var rightAction: GestureAction {
        didSet { defaults.set(rightAction.rawValue, forKey: "action_right") }
    }
    @Published var upAction: GestureAction {
        didSet { defaults.set(upAction.rawValue, forKey: "action_up") }
    }
    @Published var downAction: GestureAction {
        didSet { defaults.set(downAction.rawValue, forKey: "action_down") }
    }

    private init() {
        isEnabled = defaults.object(forKey: "enabled") as? Bool ?? true
        triggerButton = TriggerButton(rawValue: defaults.string(forKey: "triggerButton") ?? "") ?? .both
        triggerTiming = TriggerTiming(rawValue: defaults.string(forKey: "triggerTiming") ?? "") ?? .instant
        let dist = defaults.double(forKey: "minDistance")
        minDistance = dist > 0 ? dist : 45.0
        leftAction = GestureAction(rawValue: defaults.string(forKey: "action_left") ?? "") ?? .prevSpace
        rightAction = GestureAction(rawValue: defaults.string(forKey: "action_right") ?? "") ?? .nextSpace
        upAction = GestureAction(rawValue: defaults.string(forKey: "action_up") ?? "") ?? .missionControl
        downAction = GestureAction(rawValue: defaults.string(forKey: "action_down") ?? "") ?? .disabled
    }

    func action(for direction: String) -> GestureAction {
        switch direction {
        case "left": return leftAction
        case "right": return rightAction
        case "up": return upAction
        case "down": return downAction
        default: return .disabled
        }
    }

    func resetDefaults() {
        isEnabled = true
        triggerButton = .both
        triggerTiming = .instant
        minDistance = 45.0
        leftAction = .prevSpace
        rightAction = .nextSpace
        upAction = .missionControl
        downAction = .disabled
    }
}

// MARK: - Event Tap Daemon

final class GestureDaemon {
    private var eventTap: CFMachPort?
    private var startPoint: CGPoint?
    private var isDragging = false
    private var triggeredThisDrag = false
    private var activeButton: CGMouseButton?

    func start() {
        let mask: CGEventMask =
            (1 << CGEventType.rightMouseDown.rawValue) |
            (1 << CGEventType.rightMouseDragged.rawValue) |
            (1 << CGEventType.rightMouseUp.rawValue) |
            (1 << CGEventType.otherMouseDown.rawValue) |
            (1 << CGEventType.otherMouseDragged.rawValue) |
            (1 << CGEventType.otherMouseUp.rawValue)

        let selfPtr = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, refcon -> Unmanaged<CGEvent>? in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let daemon = Unmanaged<GestureDaemon>.fromOpaque(refcon).takeUnretainedValue()
                return daemon.handle(type: type, event: event)
            },
            userInfo: selfPtr
        ) else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                self.start()
            }
            return
        }

        self.eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func allowsButton(_ type: CGEventType, event: CGEvent) -> CGMouseButton? {
        let cfg = GestureConfig.shared
        guard cfg.isEnabled else { return nil }
        switch type {
        case .rightMouseDown, .rightMouseDragged, .rightMouseUp:
            return (cfg.triggerButton == .middle) ? nil : .right
        case .otherMouseDown, .otherMouseDragged, .otherMouseUp:
            guard event.getIntegerValueField(.mouseEventButtonNumber) == 2 else { return nil }
            return (cfg.triggerButton == .right) ? nil : .center
        default:
            return nil
        }
    }

    private func direction(dx: CGFloat, dy: CGFloat) -> String {
        if abs(dx) > abs(dy) {
            return dx < 0 ? "left" : "right"
        } else {
            return dy < 0 ? "up" : "down"
        }
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        switch type {
        case .rightMouseDown, .otherMouseDown:
            guard let btn = allowsButton(type, event: event) else {
                return Unmanaged.passUnretained(event)
            }
            startPoint = event.location
            activeButton = btn
            isDragging = false
            triggeredThisDrag = false
            return Unmanaged.passUnretained(event)

        case .rightMouseDragged, .otherMouseDragged:
            guard let start = startPoint, activeButton != nil else {
                return Unmanaged.passUnretained(event)
            }
            let cur = event.location
            let dx = cur.x - start.x
            let dy = cur.y - start.y
            let cfg = GestureConfig.shared
            if hypot(dx, dy) >= CGFloat(cfg.minDistance) {
                isDragging = true
                if cfg.triggerTiming == .instant && !triggeredThisDrag {
                    triggeredThisDrag = true
                    let dir = direction(dx: dx, dy: dy)
                    cfg.action(for: dir).perform()
                }
            }
            return isDragging ? nil : Unmanaged.passUnretained(event)

        case .rightMouseUp, .otherMouseUp:
            guard let start = startPoint, activeButton != nil else {
                return Unmanaged.passUnretained(event)
            }
            let cur = event.location
            let dx = cur.x - start.x
            let dy = cur.y - start.y
            let wasDragging = isDragging
            let alreadyTriggered = triggeredThisDrag
            startPoint = nil
            activeButton = nil
            isDragging = false
            triggeredThisDrag = false

            let cfg = GestureConfig.shared
            if wasDragging && hypot(dx, dy) >= CGFloat(cfg.minDistance) {
                if !alreadyTriggered {
                    let dir = direction(dx: dx, dy: dy)
                    cfg.action(for: dir).perform()
                }
                return nil
            }
            return Unmanaged.passUnretained(event)

        default:
            return Unmanaged.passUnretained(event)
        }
    }
}

// MARK: - Lightweight SwiftUI Frontend

struct SettingsView: View {
    @ObservedObject var config = GestureConfig.shared
    @State private var isTrusted = AXIsProcessTrusted()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("MouseGesture")
                        .font(.title2.bold())
                    Text("Lightweight macOS space & window gestures")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: $config.isEnabled)
                    .toggleStyle(.switch)
                    .labelsHidden()
            }

            if !isTrusted {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("Accessibility permission required")
                        .font(.subheadline)
                    Spacer()
                    Button("Open Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .controlSize(.small)
                }
                .padding(10)
                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            }

            GroupBox("Input & Sensitivity") {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("Trigger Button", selection: $config.triggerButton) {
                        ForEach(TriggerButton.allCases) { btn in
                            Text(btn.rawValue).tag(btn)
                        }
                    }
                    Picker("Trigger Timing", selection: $config.triggerTiming) {
                        ForEach(TriggerTiming.allCases) { t in
                            Text(t.rawValue).tag(t)
                        }
                    }
                    HStack {
                        Text("Drag Distance")
                        Spacer()
                        Slider(value: $config.minDistance, in: 25...90, step: 5)
                            .frame(width: 160)
                        Text("\(Int(config.minDistance)) px")
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                    }
                }
                .padding(6)
            }

            GroupBox("Gesture Actions") {
                VStack(spacing: 10) {
                    Picker("Drag Left", selection: $config.leftAction) {
                        ForEach(GestureAction.allCases) { a in Text(a.rawValue).tag(a) }
                    }
                    Picker("Drag Right", selection: $config.rightAction) {
                        ForEach(GestureAction.allCases) { a in Text(a.rawValue).tag(a) }
                    }
                    Picker("Drag Up", selection: $config.upAction) {
                        ForEach(GestureAction.allCases) { a in Text(a.rawValue).tag(a) }
                    }
                    Picker("Drag Down", selection: $config.downAction) {
                        ForEach(GestureAction.allCases) { a in Text(a.rawValue).tag(a) }
                    }
                }
                .padding(6)
            }

            HStack {
                Button("Reset Defaults") {
                    config.resetDefaults()
                }
                Spacer()
                Text(isTrusted ? "Accessibility: Active" : "Accessibility: Pending")
                    .font(.caption)
                    .foregroundStyle(isTrusted ? .green : .secondary)
            }
        }
        .padding(18)
        .frame(width: 420)
        .onReceive(Timer.publish(every: 2.0, on: .main, in: .common).autoconnect()) { _ in
            isTrusted = AXIsProcessTrusted()
        }
    }
}

// MARK: - App Delegate & Menu Bar

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var settingsWindow: NSWindow?
    private let daemon = GestureDaemon()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        updateIcon()
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        daemon.start()
    }

    private func updateIcon() {
        let name = GestureConfig.shared.isEnabled ? "cursorarrow.motionlines" : "cursorarrow"
        let img = NSImage(systemSymbolName: name, accessibilityDescription: "MouseGesture")
        img?.isTemplate = true
        statusItem.button?.image = img
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let cfg = GestureConfig.shared

        let enabledItem = NSMenuItem(title: "Enable MouseGesture", action: #selector(toggleEnabled), keyEquivalent: "")
        enabledItem.state = cfg.isEnabled ? .on : .off
        menu.addItem(enabledItem)

        menu.addItem(NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ","))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit MouseGesture", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func toggleEnabled() {
        GestureConfig.shared.isEnabled.toggle()
        updateIcon()
    }

    @objc private func openSettings() {
        if let win = settingsWindow {
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let hosting = NSHostingController(rootView: SettingsView())
        let win = NSWindow(contentViewController: hosting)
        win.title = "MouseGesture Settings"
        win.styleMask = [.titled, .closable]
        win.isReleasedWhenClosed = false
        win.center()
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow = win
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()

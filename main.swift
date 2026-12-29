import Cocoa
import ApplicationServices

// MARK: - Lightweight Preferences

enum TriggerButton: String, CaseIterable {
    case both = "Right & Middle Click"
    case right = "Right Click Only"
    case middle = "Middle Click Only"
}

enum TriggerTiming: String, CaseIterable {
    case instant = "Instant (Mid-Drag)"
    case onRelease = "On Release (Mouse Up)"
}

enum GestureAction: String, CaseIterable {
    case disabled = "Disabled"
    case prevSpace = "Previous Space (⌃←)"
    case nextSpace = "Next Space (⌃→)"
    case missionControl = "Mission Control (⌃↑)"
    case appExpose = "App Exposé (⌃↓)"
    case back = "Back (⌘[)"
    case forward = "Forward (⌘])"
    case minimize = "Minimize Window (⌘M)"
    case closeTab = "Close Tab (⌘W)"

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
            sendKey(33, flags: .maskCommand) // '['
        case .forward:
            sendKey(30, flags: .maskCommand) // ']'
        case .minimize:
            sendKey(46, flags: .maskCommand) // 'm'
        case .closeTab:
            sendKey(13, flags: .maskCommand) // 'w'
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

final class GestureConfig {
    static let shared = GestureConfig()
    private let defaults = UserDefaults.standard

    var isEnabled: Bool {
        get { defaults.object(forKey: "enabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "enabled") }
    }

    var triggerButton: TriggerButton {
        get { TriggerButton(rawValue: defaults.string(forKey: "triggerButton") ?? "") ?? .both }
        set { defaults.set(newValue.rawValue, forKey: "triggerButton") }
    }

    var triggerTiming: TriggerTiming {
        get { TriggerTiming(rawValue: defaults.string(forKey: "triggerTiming") ?? "") ?? .instant }
        set { defaults.set(newValue.rawValue, forKey: "triggerTiming") }
    }

    var minDistance: CGFloat {
        get {
            let v = defaults.double(forKey: "minDistance")
            return v > 0 ? CGFloat(v) : 45.0
        }
        set { defaults.set(Double(newValue), forKey: "minDistance") }
    }

    func action(for direction: String) -> GestureAction {
        let key = "action_\(direction)"
        if let raw = defaults.string(forKey: key), let act = GestureAction(rawValue: raw) {
            return act
        }
        switch direction {
        case "left": return .prevSpace
        case "right": return .nextSpace
        case "up": return .missionControl
        default: return .disabled
        }
    }

    func setAction(_ action: GestureAction, for direction: String) {
        defaults.set(action.rawValue, forKey: "action_\(direction)")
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
            if hypot(dx, dy) >= cfg.minDistance {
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
            if wasDragging && hypot(dx, dy) >= cfg.minDistance {
                if !alreadyTriggered {
                    let dir = direction(dx: dx, dy: dy)
                    cfg.action(for: dir).perform()
                }
                return nil // Suppress context menu after gesture
            }
            return Unmanaged.passUnretained(event)

        default:
            return Unmanaged.passUnretained(event)
        }
    }
}

// MARK: - Lightweight Menu Bar UI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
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
        menu.addItem(.separator())

        // Trigger Button submenu
        let btnMenu = NSMenu()
        for btn in TriggerButton.allCases {
            let item = NSMenuItem(title: btn.rawValue, action: #selector(selectButton(_:)), keyEquivalent: "")
            item.representedObject = btn.rawValue
            item.state = (cfg.triggerButton == btn) ? .on : .off
            btnMenu.addItem(item)
        }
        let btnParent = NSMenuItem(title: "Trigger Button", action: nil, keyEquivalent: "")
        btnParent.submenu = btnMenu
        menu.addItem(btnParent)

        // Trigger Timing submenu
        let timingMenu = NSMenu()
        for t in TriggerTiming.allCases {
            let item = NSMenuItem(title: t.rawValue, action: #selector(selectTiming(_:)), keyEquivalent: "")
            item.representedObject = t.rawValue
            item.state = (cfg.triggerTiming == t) ? .on : .off
            timingMenu.addItem(item)
        }
        let timingParent = NSMenuItem(title: "Trigger Timing", action: nil, keyEquivalent: "")
        timingParent.submenu = timingMenu
        menu.addItem(timingParent)

        // Sensitivity submenu
        let sensMenu = NSMenu()
        for (label, val) in [("Short (30 px)", 30.0), ("Normal (45 px)", 45.0), ("Long (70 px)", 70.0)] {
            let item = NSMenuItem(title: label, action: #selector(selectDistance(_:)), keyEquivalent: "")
            item.representedObject = val
            item.state = (abs(cfg.minDistance - val) < 1.0) ? .on : .off
            sensMenu.addItem(item)
        }
        let sensParent = NSMenuItem(title: "Drag Distance", action: nil, keyEquivalent: "")
        sensParent.submenu = sensMenu
        menu.addItem(sensParent)

        menu.addItem(.separator())

        // Per-direction action submenus
        for (dir, label) in [("left", "Drag Left"), ("right", "Drag Right"), ("up", "Drag Up"), ("down", "Drag Down")] {
            let sub = NSMenu()
            let current = cfg.action(for: dir)
            for act in GestureAction.allCases {
                let item = NSMenuItem(title: act.rawValue, action: #selector(selectAction(_:)), keyEquivalent: "")
                item.representedObject = [dir, act.rawValue]
                item.state = (current == act) ? .on : .off
                sub.addItem(item)
            }
            let parent = NSMenuItem(title: "\(label): \(current.rawValue)", action: nil, keyEquivalent: "")
            parent.submenu = sub
            menu.addItem(parent)
        }

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit MouseGesture", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func toggleEnabled() {
        GestureConfig.shared.isEnabled.toggle()
        updateIcon()
    }

    @objc private func selectButton(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let btn = TriggerButton(rawValue: raw) {
            GestureConfig.shared.triggerButton = btn
        }
    }

    @objc private func selectTiming(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let t = TriggerTiming(rawValue: raw) {
            GestureConfig.shared.triggerTiming = t
        }
    }

    @objc private func selectDistance(_ sender: NSMenuItem) {
        if let val = sender.representedObject as? Double {
            GestureConfig.shared.minDistance = CGFloat(val)
        }
    }

    @objc private func selectAction(_ sender: NSMenuItem) {
        if let pair = sender.representedObject as? [String], pair.count == 2,
           let act = GestureAction(rawValue: pair[1]) {
            GestureConfig.shared.setAction(act, for: pair[0])
        }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()

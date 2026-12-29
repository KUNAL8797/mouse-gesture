import Cocoa
import ApplicationServices

func mgLog(_ msg: String) {
    let line = "\(Date()): \(msg)\n"
    if let data = line.data(using: .utf8) {
        let url = URL(fileURLWithPath: "/tmp/mousegesture.log")
        if FileManager.default.fileExists(atPath: url.path),
           let fh = try? FileHandle(forWritingTo: url) {
            fh.seekToEndOfFile()
            fh.write(data)
            fh.closeFile()
        } else {
            try? data.write(to: url)
        }
    }
}

final class GestureDaemon {
    private var eventTap: CFMachPort?
    private var startPoint: CGPoint?
    private var isDragging = false
    private var activeButton: CGMouseButton?
    private let minDistance: CGFloat = 45.0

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
            mgLog("tapCreate FAILED (AXIsProcessTrusted=\(AXIsProcessTrusted()))")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                self.start()
            }
            return
        }

        mgLog("tapCreate SUCCEEDED (AXIsProcessTrusted=\(AXIsProcessTrusted()))")

        self.eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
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
            let btn: CGMouseButton = (type == .rightMouseDown) ? .right : .center
            if type == .otherMouseDown && event.getIntegerValueField(.mouseEventButtonNumber) != 2 {
                return Unmanaged.passUnretained(event)
            }
            startPoint = event.location
            activeButton = btn
            isDragging = false
            return Unmanaged.passUnretained(event)

        case .rightMouseDragged, .otherMouseDragged:
            guard let start = startPoint, activeButton != nil else {
                return Unmanaged.passUnretained(event)
            }
            let cur = event.location
            let dx = cur.x - start.x
            let dy = cur.y - start.y
            if hypot(dx, dy) >= minDistance {
                isDragging = true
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
            startPoint = nil
            activeButton = nil
            isDragging = false

            if wasDragging && hypot(dx, dy) >= minDistance {
                if abs(dx) > abs(dy) {
                    if dx < 0 {
                        sendControlArrow(keyCode: 123) // Control + Left
                    } else {
                        sendControlArrow(keyCode: 124) // Control + Right
                    }
                } else if dy < 0 {
                    sendControlArrow(keyCode: 126) // Control + Up
                }
                return nil // Suppress context menu after gesture
            }
            return Unmanaged.passUnretained(event)

        default:
            return Unmanaged.passUnretained(event)
        }
    }

    private func sendControlArrow(keyCode: CGKeyCode) {
        let src = CGEventSource(stateID: .hidSystemState)
        let flags: CGEventFlags = [.maskControl, .maskSecondaryFn]
        if let down = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: true),
           let up = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false) {
            down.flags = flags
            up.flags = flags
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let daemon = GestureDaemon()

// Prompt for Accessibility if not yet trusted
let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
_ = AXIsProcessTrustedWithOptions(opts)

daemon.start()
app.run()

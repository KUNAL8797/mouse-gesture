# MouseGesture for macOS

A lightweight, zero-dependency native macOS utility that lets you **switch Spaces (Desktops) and open Mission Control** by holding **Right-click** (or **Middle-click**) and dragging.

Built as a modern Swift replacement for older preference-pane gesture tools that stop working on newer macOS versions (works on macOS 13 through macOS 27+, Apple Silicon & Intel).

## Gestures

Hold **Right-click** (or **Middle-click**) and drag at least `45 px`:

| Gesture | Action | macOS Shortcut |
| --- | --- | --- |
| Drag **Left** | Switch to previous Space / Desktop | `Control + Left Arrow` |
| Drag **Right** | Switch to next Space / Desktop | `Control + Right Arrow` |
| Drag **Up** | Open Mission Control | `Control + Up Arrow` |

Normal right-clicks and middle-clicks pass through untouched.

---

## Quick Install (1 Minute)

### 1. Prerequisites
Make sure Apple's Command Line Tools are installed (skip if you already have Xcode or `swiftc`):
```bash
xcode-select --install
```

### 2. Clone and Install
```bash
git clone https://github.com/KUNAL8797/mouse-gesture.git
cd mouse-gesture
chmod +x install.sh
./install.sh
```

This compiles `MouseGesture.app`, signs it locally, installs it to `/Applications/MouseGesture.app`, and launches it.

### 3. Grant Accessibility Permission (One-Time)
macOS requires Accessibility access so `MouseGesture` can listen for drags and send Space-switching shortcuts:

1. Open **System Settings → Privacy & Security → Accessibility**  
   *(On macOS 27+, this appears under **Privacy & Security → System & App Protection Override**.)*
2. Click **`+`** and select **`/Applications/MouseGesture.app`**.
3. Make sure **MouseGesture** is toggled **ON**.

It retries automatically every 2 seconds, so gestures start working immediately once enabled.

---

## Requirements in macOS Settings
- You must have **at least 2 Desktops/Spaces** (or a fullscreen app) to switch left/right.
- Ensure **System Settings → Keyboard → Keyboard Shortcuts → Mission Control** has **Move left a space**, **Move right a space**, and **Mission Control** enabled.

---

## Optional: Run at Login
To start `MouseGesture` automatically when you log in:
1. Open **System Settings → General → Login Items & Extensions**.
2. Under **Open at Login**, click **`+`** and add **`/Applications/MouseGesture.app`**.

---

## Troubleshooting
- **Nothing happens when dragging?**  
  Check `/tmp/mousegesture.log` — if you see `AXIsProcessTrusted=false`, remove `MouseGesture` from Accessibility (`-`) and re-add `/Applications/MouseGesture.app` (`+`).
- **Context menu pops up after dragging?**  
  Make sure you drag at least `45 px` before releasing. You can adjust `minDistance` in `main.swift` and re-run `./install.sh`.

---

## Uninstall
```bash
pkill -x MouseGesture || true
rm -rf /Applications/MouseGesture.app
```

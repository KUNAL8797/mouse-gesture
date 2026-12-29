<div align="center">

<img src="assets/logo.png" width="96" height="96" alt="MouseGesture Logo">

# MouseGesture

**Switch macOS Spaces and open Mission Control with a quick Right-Click or Middle-Click drag.**

[![macOS](https://img.shields.io/badge/macOS-13%2B%20(Sonoma%20%E2%86%92%20Tahoe)-000000?style=for-the-badge&logo=apple&logoColor=white)](#quick-install)
[![Architecture](https://img.shields.io/badge/Apple%20Silicon%20%26%20Intel-universal-f5a542?style=for-the-badge)](#quick-install)
[![Swift](https://img.shields.io/badge/Swift-Zero%20Dependencies-F05138?style=for-the-badge&logo=swift&logoColor=white)](#how-it-works)

[Demo](#demo) &bull;
[Gestures](#gestures) &bull;
[Quick Install](#quick-install) &bull;
[Permissions](#2-grant-accessibility-permission-one-time) &bull;
[Customize](#customization) &bull;
[Troubleshooting](#troubleshooting)

</div>

---

## Demo

<p align="center">
  <img src="assets/demo.gif" width="760" alt="MouseGesture demo showing Right-Click drag Left, Right, and Up to switch macOS Spaces and open Mission Control">
</p>

> [!TIP]
> **Why MouseGesture?** Older preference-pane gesture tools (like `xGestures` built in 2023) often stop capturing mouse drags on newer macOS releases. `MouseGesture` is a single native Swift binary using `CGEventTap` directly — no Xcode project, no third-party dependencies, and ~1 MB total footprint.

---

## Gestures

Hold **Right-Click** (or **Middle-Click**) and drag at least `45 px`:

| Gesture | Action | macOS Shortcut |
| :--- | :--- | :--- |
| ⬅️ **Drag Left** | Switch to **Previous Space / Desktop** | `Control + Left Arrow` |
| ➡️ **Drag Right** | Switch to **Next Space / Desktop** | `Control + Right Arrow` |
| ⬆️ **Drag Up** | Open **Mission Control** | `Control + Up Arrow` |

Normal right-clicks and middle-clicks pass through untouched.

---

## Quick Install

### Prerequisites
Apple's Command Line Tools (`swiftc`). If you don't have them yet:
```bash
xcode-select --install
```

### 1. Clone & Build in One Command
```bash
git clone https://github.com/KUNAL8797/mouse-gesture.git
cd mouse-gesture
./install.sh
```

`install.sh` automatically:
1. Detects your Mac's architecture (`arm64` Apple Silicon or `x86_64` Intel)
2. Compiles `main.swift` into `/Applications/MouseGesture.app`
3. Ad-hoc signs the app bundle
4. Installs a `LaunchAgent` (`~/Library/LaunchAgents/com.local.mousegesture.plist`) so it starts automatically after logout or reboot and stays running (`KeepAlive`)

### 2. Grant Accessibility Permission (One-Time)
macOS requires Accessibility access so `MouseGesture` can listen for mouse drags and post Space-switching shortcuts:

1. Open **System Settings → Privacy & Security → Accessibility**  
   *(On macOS 27+, this is under **Privacy & Security → System & App Protection Override**.)*
2. Click **`+`** and select **`/Applications/MouseGesture.app`**.
3. Make sure **MouseGesture** is toggled **ON**.

> [!NOTE]
> `MouseGesture` checks `AXIsProcessTrusted()` every 2 seconds — as soon as you toggle it on, gestures start working immediately without needing a restart.

---

## macOS Requirements

- Have **at least 2 Spaces / Desktops** (or a fullscreen window) open to switch left and right.
- In **System Settings → Keyboard → Keyboard Shortcuts → Mission Control**, verify these are enabled:
  - **Mission Control** (`Control + ↑`)
  - **Move left a space** (`Control + ←`)
  - **Move right a space** (`Control + →`)

---

## Auto-Start on Login / Reboot

`./install.sh` sets this up automatically via `~/Library/LaunchAgents/com.local.mousegesture.plist` (`RunAtLoad` + `KeepAlive`), so `MouseGesture` keeps working after logging out or restarting your Mac.

---

## Customization

Click the **MouseGesture** icon in the macOS menu bar and choose **Settings…** (`⌘,`) to open the lightweight native settings window:

- **Enable / Disable** gestures with a single toggle (plus a live Accessibility status indicator)
- **Trigger Button**: Right & Middle Click, Right Click Only, or Middle Click Only
- **Trigger Timing**: **Instant (Mid-Drag)** (zero release lag) or **On Release (Mouse Up)**
- **Drag Distance**: Slider from `25 px` to `90 px` (default `45 px`)
- **Gesture Actions** for **Drag Left**, **Drag Right**, **Drag Up**, and **Drag Down**:
  - Previous Space (`⌃←`), Next Space (`⌃→`), Mission Control (`⌃↑`), App Exposé (`⌃↓`)
  - Browser Back (`⌘[`), Forward (`⌘]`), Minimize (`⌘M`), Close Tab (`⌘W`), or Disabled

<details>
<summary><strong>Advanced: Customize in Swift</strong></summary>

You can also add custom actions in `GestureAction` inside `main.swift` and rebuild with `./install.sh`.

</details>

---

## Troubleshooting

<details>
<summary><strong>Gestures aren't triggering</strong></summary>

1. Check `/tmp/mousegesture.log`:
   ```bash
   cat /tmp/mousegesture.log
   ```
2. If you see `AXIsProcessTrusted=false`, remove `MouseGesture` from **Accessibility / System & App Protection Override** (`-`) and re-add `/Applications/MouseGesture.app` (`+`).
3. Verify `MouseGesture` is running:
   ```bash
   pgrep -lf MouseGesture
   ```

</details>

<details>
<summary><strong>Uninstall</strong></summary>

```bash
launchctl unload ~/Library/LaunchAgents/com.local.mousegesture.plist 2>/dev/null || true
rm -f ~/Library/LaunchAgents/com.local.mousegesture.plist
pkill -x MouseGesture || true
rm -rf /Applications/MouseGesture.app
```

</details>

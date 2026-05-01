# LiquidTerm

A multiplatform SSH and local terminal emulator for macOS and iOS, built with SwiftTerm and Citadel.

## Architecture

The package is split into four modules with a strict layering rule: lower layers never import higher layers.

```
LiquidTermMac (executable, macOS 15+)
LiquidTermMobile (library, iOS 18+, built via Xcode)
        │
        ▼
LiquidTermUI   — shared SwiftUI views (TerminalView, ConnectionSheet, SettingsView)
        │
        ▼
LiquidTermCore — transport, session management, settings (no UI imports)
```

### LiquidTermCore

Platform-agnostic logic. No `SwiftUI` or `AppKit` imports.

| Directory | Responsibility |
|-----------|----------------|
| `Transport/` | `TransportProtocol`, `LocalPTYTransport`, `SSHTransport` |
| `Session/` | `SessionManager`, `ConnectionStore` |
| `Settings/` | `SettingsStore` |

**Dependencies:** [Citadel](https://github.com/orlandos-nl/Citadel) (SSH client, built on SwiftNIO + Crypto)

### LiquidTermUI

Shared SwiftUI views consumed by both platform targets.

| File | Responsibility |
|------|----------------|
| `LiquidTerminalView.swift` | SwiftTerm terminal wrapper view |
| `ConnectionSheet.swift` | New-connection modal |
| `SettingsView.swift` | App settings form |

**Dependencies:** LiquidTermCore, [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm)

### LiquidTermMac

macOS 15+ executable with Liquid Glass chrome and AppKit lifecycle.

| File | Responsibility |
|------|----------------|
| `main.swift` | Entry point |
| `MacAppDelegate.swift` | `NSApplicationDelegate` |
| `LiquidGlassWindow.swift` | Custom `NSWindow` with Liquid Glass chrome |
| `LiquidGlassBackground.swift` | Background blur / vibrancy layer |

**Dependencies:** LiquidTermCore, LiquidTermUI, SwiftTerm

### LiquidTermMobile

iOS/iPadOS 18+ library target. Resolved by SPM for dependency purposes; the app wrapper lives in an Xcode project.

| File | Responsibility |
|------|----------------|
| `LiquidTermMobileApp.swift` | `@main` app entry point |
| `MobileTerminalView.swift` | Platform-adapted terminal view |

**Dependencies:** LiquidTermCore, LiquidTermUI, SwiftTerm

## Primary Dependencies

| Package | Version | Purpose |
|---------|---------|---------|
| [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm) | ≥ 1.2.0 | VT100/xterm terminal emulator engine |
| [Citadel](https://github.com/orlandos-nl/Citadel) | ≥ 0.12.0 | Pure-Swift SSH client (SwiftNIO + swift-crypto) |

## Build

**Requirements:** Xcode 16+ or Swift 6 toolchain, macOS 15+

```bash
# Resolve dependencies
swift package resolve

# Build the macOS executable and all libraries
swift build

# Run tests
swift test

# Build release
swift build -c release
```

> The `LiquidTermMobile` target requires Xcode — `swift build` skips it on macOS because it has no runnable product in that context. Open the Xcode project to build for iOS/iPadOS.

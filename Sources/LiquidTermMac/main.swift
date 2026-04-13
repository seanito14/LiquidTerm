// main.swift — macOS executable entry point.
//
// AppDelegate-first launch for full control over window creation.
// No SwiftUI @main — we manage NSApplication lifecycle directly.
//
// Copyright (c) 2026 LiquidTerm contributors — MIT License

import AppKit

let app = NSApplication.shared
let delegate = MacAppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.activate(ignoringOtherApps: true)
app.run()

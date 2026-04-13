// LiquidTermApp.swift
// LiquidTerm entry point.
//
// Not using SwiftUI's @main App because we want full control over window
// creation and NSApplication lifecycle for the no-chrome, custom glass window.
// AppDelegate-first start avoids SwiftUI implicitly adding default menu/chrome.
//
// Copyright (c) 2026 LiquidTerm contributors
// MIT License — see LICENSE

import AppKit

@MainActor
func runLiquidTerm() -> Never {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    app.activate(ignoringOtherApps: true)
    app.run()
    exit(0)
}

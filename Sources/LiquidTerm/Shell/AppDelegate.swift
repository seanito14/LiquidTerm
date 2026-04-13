// AppDelegate.swift
// Minimal AppKit application lifecycle for LiquidTerm.
//
// This is a replacement for Ghostty's 1,323-line AppDelegate stripped to
// the essentials: create the window, wire the Ghostty app, expose the
// delegate protocol so callbacks can find the active surface.
//
// Copyright (c) 2026 LiquidTerm contributors
// MIT License — see LICENSE

import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, GhosttyAppDelegate {
    let ghostty = Ghostty.App()
    let settings = SettingsStore()

    var mainWindow: LiquidGlassWindow?
    var activeSurface: Ghostty.SurfaceView?

    // MARK: - NSApplicationDelegate

    func applicationDidFinishLaunching(_ notification: Notification) {
        ghostty.delegate = self

        // Build the window programmatically so we avoid storyboards/xibs.
        let initial = NSRect(x: 0, y: 0, width: 960, height: 600)
        let window = LiquidGlassWindow(contentRect: initial)
        window.center()

        let container = LiquidGlassContainerView()
        window.contentView = container

        // TODO: surface mount — requires Ghostty.App in `.ready` state and
        // a fully-built surface view. Wire this in Phase 0.5 when the
        // Ghostty runtime callbacks land.

        self.mainWindow = window
        window.makeKeyAndOrderFront(nil)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    // MARK: - GhosttyAppDelegate

    func findSurface(forUUID uuid: UUID) -> Ghostty.SurfaceView? {
        // v0: single surface. Multi-surface comes in v1 with splits.
        if activeSurface?.id == uuid { return activeSurface }
        return nil
    }
}

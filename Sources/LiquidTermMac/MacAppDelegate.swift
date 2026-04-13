// MacAppDelegate.swift
// macOS application lifecycle — creates the Liquid Glass window and
// mounts a SwiftTerm local terminal inside it.
//
// Copyright (c) 2026 LiquidTerm contributors — MIT License

import AppKit
import SwiftUI
import SwiftTerm
import LiquidTermCore
import LiquidTermUI

final class MacAppDelegate: NSObject, NSApplicationDelegate {
    let settings = SettingsStore()
    let connections = ConnectionStore()

    var mainWindow: LiquidGlassWindow?
    var terminalView: LocalProcessTerminalView?

    // MARK: - NSApplicationDelegate

    func applicationDidFinishLaunching(_ notification: Notification) {
        let initial = NSRect(x: 0, y: 0, width: 960, height: 600)
        let window = LiquidGlassWindow(contentRect: initial)
        window.center()

        let container = LiquidGlassContainerView()
        window.contentView = container

        // SwiftTerm local terminal — immediate local shell.
        let term = LocalProcessTerminalView(frame: container.bounds)
        let font = NSFont.monospacedSystemFont(
            ofSize: CGFloat(settings.fontSize),
            weight: .regular
        )
        term.font = font

        container.mountSurface(term)

        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        term.startProcess(executable: shell, environment: nil)

        self.terminalView = term
        self.mainWindow = window
        window.makeKeyAndOrderFront(nil)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    // MARK: - Menu actions

    @IBAction func showSettings(_ sender: Any?) {
        let settingsView = SettingsView(settings: settings)
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 400),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        panel.contentView = NSHostingView(rootView: settingsView)
        panel.title = "Settings"
        panel.center()
        panel.makeKeyAndOrderFront(nil)
    }

    @IBAction func showConnections(_ sender: Any?) {
        let sheet = ConnectionSheet(store: connections) { [weak self] host in
            // TODO: open SSH session to selected host
            _ = self
            _ = host
        }
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 500),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        panel.contentView = NSHostingView(rootView: sheet)
        panel.title = "Connections"
        panel.center()
        panel.makeKeyAndOrderFront(nil)
    }

    @IBAction func increaseFontSize(_ sender: Any?) {
        settings.increaseFontSize()
        updateTerminalFont()
    }

    @IBAction func decreaseFontSize(_ sender: Any?) {
        settings.decreaseFontSize()
        updateTerminalFont()
    }

    @MainActor private func updateTerminalFont() {
        let font = NSFont.monospacedSystemFont(
            ofSize: CGFloat(settings.fontSize),
            weight: .regular
        )
        terminalView?.font = font
    }
}

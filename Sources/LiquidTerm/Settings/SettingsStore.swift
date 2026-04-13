// SettingsStore.swift
// Minimal persisted settings for LiquidTerm v0.
//
// Accessibility note: font size is live-scalable and persists across launches.
// This is the single most important user-facing setting per the LiquidTerm brief.
//
// Copyright (c) 2026 LiquidTerm contributors
// MIT License — see LICENSE

import SwiftUI
import Combine

final class SettingsStore: ObservableObject {
    private let defaults: UserDefaults

    // MARK: - Keys

    private enum Key {
        static let fontFamily = "liquidterm.font.family"
        static let fontSize = "liquidterm.font.size"
        static let backgroundOpacity = "liquidterm.window.opacity"
        static let cursorStyle = "liquidterm.cursor.style"
    }

    // MARK: - Published

    /// Monospace font family. Default: SF Mono — ships with macOS and is
    /// engineered for legibility at small point sizes.
    @Published var fontFamily: String {
        didSet { defaults.set(fontFamily, forKey: Key.fontFamily) }
    }

    /// Font point size. Live-scalable. Persisted.
    /// Minimum 9pt (still legible on SF Mono), maximum 36pt.
    @Published var fontSize: Double {
        didSet {
            let clamped = max(9.0, min(36.0, fontSize))
            if clamped != fontSize {
                fontSize = clamped
                return
            }
            defaults.set(fontSize, forKey: Key.fontSize)
        }
    }

    /// Window background opacity. 1.0 = fully glass; 0.0 = transparent.
    /// We clamp to [0.55, 0.95] so the terminal stays readable.
    @Published var backgroundOpacity: Double {
        didSet {
            let clamped = max(0.55, min(0.95, backgroundOpacity))
            if clamped != backgroundOpacity {
                backgroundOpacity = clamped
                return
            }
            defaults.set(backgroundOpacity, forKey: Key.backgroundOpacity)
        }
    }

    /// Cursor style: "block" | "bar" | "underline"
    @Published var cursorStyle: String {
        didSet { defaults.set(cursorStyle, forKey: Key.cursorStyle) }
    }

    // MARK: - Init

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.fontFamily = defaults.string(forKey: Key.fontFamily) ?? "SF Mono"
        self.fontSize = defaults.object(forKey: Key.fontSize) as? Double ?? 13.0
        self.backgroundOpacity = defaults.object(forKey: Key.backgroundOpacity) as? Double ?? 0.82
        self.cursorStyle = defaults.string(forKey: Key.cursorStyle) ?? "block"
    }

    // MARK: - Live scaling

    func increaseFontSize() { fontSize += 1 }
    func decreaseFontSize() { fontSize -= 1 }
    func resetFontSize() { fontSize = 13.0 }
}

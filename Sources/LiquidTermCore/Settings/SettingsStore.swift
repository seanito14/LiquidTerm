// SettingsStore.swift
// Persisted terminal settings for LiquidTerm.
//
// Accessibility note: font size is live-scalable and persists across launches.
// This is the single most important user-facing setting.
//
// Copyright (c) 2026 LiquidTerm contributors — MIT License

import Foundation
import Combine

public final class SettingsStore: ObservableObject {
    private let defaults: UserDefaults

    // MARK: - Keys

    private enum Key {
        static let fontFamily = "liquidterm.font.family"
        static let fontSize = "liquidterm.font.size"
        static let backgroundOpacity = "liquidterm.window.opacity"
        static let cursorStyle = "liquidterm.cursor.style"
        static let colorScheme = "liquidterm.appearance.colorScheme"
    }

    // MARK: - Defaults

    private enum Default {
        static let fontFamily = "SF Mono"
        static let fontSize = 14.0
        static let backgroundOpacity = 0.78
        static let cursorStyle = "bar"
        static let colorScheme = "liquid-dark"
    }

    // MARK: - Published

    /// Monospace font family. Default: SF Mono on Apple platforms.
    @Published public var fontFamily: String {
        didSet { defaults.set(fontFamily, forKey: Key.fontFamily) }
    }

    /// Font point size. Live-scalable. Persisted.
    /// Minimum 9pt (legible on SF Mono), maximum 48pt (accessibility).
    @Published public var fontSize: Double {
        didSet {
            let clamped = max(9.0, min(48.0, fontSize))
            if clamped != fontSize {
                fontSize = clamped
                return
            }
            defaults.set(fontSize, forKey: Key.fontSize)
        }
    }

    /// Background opacity. Clamped to [0.55, 0.95] for readability.
    @Published public var backgroundOpacity: Double {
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
    @Published public var cursorStyle: String {
        didSet { defaults.set(cursorStyle, forKey: Key.cursorStyle) }
    }

    /// Color scheme identifier for theming. Default: "liquid-dark".
    @Published public var colorScheme: String {
        didSet { defaults.set(colorScheme, forKey: Key.colorScheme) }
    }

    // MARK: - Init

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.fontFamily = defaults.string(forKey: Key.fontFamily) ?? Default.fontFamily
        self.fontSize = defaults.object(forKey: Key.fontSize) as? Double ?? Default.fontSize
        self.backgroundOpacity = defaults.object(forKey: Key.backgroundOpacity) as? Double ?? Default.backgroundOpacity
        self.cursorStyle = defaults.string(forKey: Key.cursorStyle) ?? Default.cursorStyle
        self.colorScheme = defaults.string(forKey: Key.colorScheme) ?? Default.colorScheme
    }

    // MARK: - Live scaling

    public func increaseFontSize() { fontSize += 1 }
    public func decreaseFontSize() { fontSize -= 1 }
    public func resetFontSize() { fontSize = Default.fontSize }
}

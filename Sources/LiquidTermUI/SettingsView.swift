// SettingsView.swift
// Terminal appearance settings — font, opacity, cursor.
//
// Copyright (c) 2026 LiquidTerm contributors — MIT License

import SwiftUI
import LiquidTermCore

public struct SettingsView: View {
    @ObservedObject var settings: SettingsStore

    public init(settings: SettingsStore) {
        self.settings = settings
    }

    public var body: some View {
        Form {
            Section("Font") {
                HStack {
                    Text("Size")
                    Spacer()
                    Text("\(Int(settings.fontSize)) pt")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 16) {
                    Button { settings.decreaseFontSize() } label: {
                        Image(systemName: "textformat.size.smaller")
                    }
                    Button { settings.resetFontSize() } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    Button { settings.increaseFontSize() } label: {
                        Image(systemName: "textformat.size.larger")
                    }
                }
                .buttonStyle(.bordered)
            }

            Section("Appearance") {
                VStack(alignment: .leading) {
                    Text("Background Opacity")
                    Slider(
                        value: $settings.backgroundOpacity,
                        in: 0.55...0.95,
                        step: 0.05
                    )
                }

                Picker("Cursor", selection: $settings.cursorStyle) {
                    Text("Block").tag("block")
                    Text("Bar").tag("bar")
                    Text("Underline").tag("underline")
                }
            }
        }
        #if os(macOS)
        .formStyle(.grouped)
        .frame(width: 320)
        #endif
    }
}

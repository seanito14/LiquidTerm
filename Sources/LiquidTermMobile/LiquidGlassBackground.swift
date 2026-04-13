// LiquidGlassBackground.swift
// iOS equivalent of the macOS Liquid Glass chrome.
//
// Uses UIVisualEffectView with .systemThinMaterial for the translucent
// glass look. On iOS 26+ this maps to Apple's Liquid Glass material.
//
// Copyright (c) 2026 LiquidTerm contributors — MIT License

#if os(iOS)

import SwiftUI
import UIKit

struct LiquidGlassBackground: UIViewRepresentable {
    func makeUIView(context: Context) -> UIVisualEffectView {
        let blur = UIBlurEffect(style: .systemThinMaterial)
        let effectView = UIVisualEffectView(effect: blur)
        return effectView
    }

    func updateUIView(_ uiView: UIVisualEffectView, context: Context) {}
}

#endif

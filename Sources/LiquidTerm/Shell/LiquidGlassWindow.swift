// LiquidGlassWindow.swift
// Ultra-minimal window with no chrome and translucent glass background.
//
// Design intent (per LiquidTerm brief):
// - No close/minimize/maximize buttons
// - Blurred, translucent background via NSVisualEffectView
// - Flat glass, no drop shadow, hairline border
// - Draggable from anywhere in the window
// - Still supports ⌘Q / ⌘W / standard window behaviors
//
// Copyright (c) 2026 LiquidTerm contributors
// MIT License — see LICENSE

import AppKit

final class LiquidGlassWindow: NSWindow {
    convenience init(contentRect: NSRect) {
        self.init(
            contentRect: contentRect,
            styleMask: [.titled, .resizable, .fullSizeContentView, .miniaturizable, .closable],
            backing: .buffered,
            defer: false
        )
        configureGlassChrome()
    }

    private func configureGlassChrome() {
        // Hide all traffic-light buttons but keep the titled style so
        // window management (focus, Mission Control, ⌘Tab) still works.
        standardWindowButton(.closeButton)?.isHidden = true
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true

        // Chrome: transparent titlebar, no title text, no separator
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        titlebarSeparatorStyle = .none
        toolbar = nil

        // Translucent background: the NSVisualEffectView below handles the blur.
        // Window itself must be clear so the effect view shows through.
        isOpaque = false
        backgroundColor = .clear

        // Flat: no drop shadow per Liquid Glass spec.
        hasShadow = false

        // Drag from anywhere — the surface view passes through mouseDown for
        // non-text regions so this is safe for a terminal window.
        isMovableByWindowBackground = true

        // Restore last size/position between launches
        setFrameAutosaveName("LiquidGlass.mainWindow")

        // Disallow automatic tabbing — LiquidTerm is single-window per process for v0.
        tabbingMode = .disallowed
    }

    // Allow the borderless-looking window to still become main/key.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Container view that fills the window with an NSVisualEffectView (blur)
/// and lets callers mount the terminal surface on top.
final class LiquidGlassContainerView: NSView {
    let effectView: NSVisualEffectView

    init() {
        self.effectView = NSVisualEffectView()
        super.init(frame: .zero)

        // `.hudWindow` gives the darkest, most diffused glass at low opacity.
        // `.sidebar` is lighter. Sean's brief says "flat glass, transparent truth" —
        // hudWindow matches that on macOS 15+/26+.
        effectView.material = .hudWindow
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.isEmphasized = false
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = 14
        effectView.layer?.masksToBounds = true

        addSubview(effectView)
        effectView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            effectView.topAnchor.constraint(equalTo: topAnchor),
            effectView.bottomAnchor.constraint(equalTo: bottomAnchor),
            effectView.leadingAnchor.constraint(equalTo: leadingAnchor),
            effectView.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// Mount the terminal surface on top of the glass layer.
    func mountSurface(_ surface: NSView) {
        surface.translatesAutoresizingMaskIntoConstraints = false
        addSubview(surface)
        // Inset the surface slightly so the glass shows through as a subtle frame.
        NSLayoutConstraint.activate([
            surface.topAnchor.constraint(equalTo: topAnchor, constant: 16),
            surface.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -16),
            surface.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            surface.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
        ])
    }

    // A hairline border drawn at the content edge.
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let path = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
            xRadius: 14,
            yRadius: 14
        )
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.12).cgColor)
        ctx.setLineWidth(1.0)
        path.stroke()
    }
}

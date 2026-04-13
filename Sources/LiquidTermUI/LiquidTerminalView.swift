// LiquidTerminalView.swift
// SwiftUI wrapper around SwiftTerm's terminal view.
//
// This is the single shared terminal surface used on both macOS and iOS.
// Platform-specific chrome (glass window, safe areas) wraps this view.
//
// Data flow wiring:
//   Inbound:  Transport → SessionManager → TerminalViewModel → TerminalView.feed(byteArray:)
//   Outbound: TerminalView (keystrokes) → TerminalViewDelegateBridge → TerminalViewModel → Transport.send()
//   Resize:   TerminalView (size change) → TerminalViewDelegateBridge → TerminalViewModel → Transport.resize()
//
// Copyright (c) 2026 LiquidTerm contributors — MIT License

import SwiftUI
import SwiftTerm
import LiquidTermCore

/// The core terminal view. Wraps SwiftTerm and bridges it to a Transport.
public struct LiquidTerminalView: View {
    @ObservedObject var settings: SettingsStore
    @StateObject private var viewModel: TerminalViewModel

    public init(settings: SettingsStore, transport: (any Transport)?) {
        self._settings = ObservedObject(wrappedValue: settings)
        self._viewModel = StateObject(wrappedValue: TerminalViewModel(transport: transport))
    }

    public var body: some View {
        SwiftTermView(viewModel: viewModel, settings: settings)
            .onChange(of: settings.fontSize) { _, _ in
                viewModel.updateFont(settings: settings)
            }
    }
}

// MARK: - ViewModel

/// Bridges SwiftTerm's delegate callbacks to the Transport layer.
///
/// Owns the two-way data path:
/// - Conforms to `TransportDelegate` so SessionManager can push received bytes here.
/// - Holds a weak reference to the `TerminalView` and calls `feed(byteArray:)` on it.
/// - Provides `sendToTransport(_:)` and `resizeTransport(cols:rows:)` for the
///   `TerminalViewDelegateBridge` to call when the user types or the view resizes.
@MainActor
public final class TerminalViewModel: ObservableObject, TransportDelegate {
    @Published public var connectionState: TransportState = .disconnected
    var transport: (any Transport)?

    /// The SwiftTerm view that renders terminal output.
    /// Set by the platform-specific representable when the view is created.
    weak var terminalView: TerminalView?

    public init(transport: (any Transport)?) {
        self.transport = transport
    }

    func updateFont(settings: SettingsStore) {
        objectWillChange.send()
    }

    /// Forward user keystrokes from SwiftTerm to the transport.
    func sendToTransport(_ data: Data) {
        guard let transport else { return }
        Task {
            try? await transport.send(data)
        }
    }

    /// Forward terminal size changes to the transport.
    func resizeTransport(cols: Int, rows: Int) {
        guard let transport else { return }
        Task {
            try? await transport.resize(cols: cols, rows: rows)
        }
    }

    // MARK: - TransportDelegate

    /// Called when the transport delivers bytes from the remote shell.
    /// Feeds them into SwiftTerm for interpretation and rendering.
    nonisolated public func transport(_ transport: any Transport, didReceive data: Data) {
        let bytes = ArraySlice([UInt8](data))
        Task { @MainActor [weak self] in
            self?.terminalView?.feed(byteArray: bytes)
        }
    }

    /// Called when the transport's connection state changes.
    nonisolated public func transport(_ transport: any Transport, stateDidChange state: TransportState) {
        Task { @MainActor [weak self] in
            self?.connectionState = state
        }
    }
}

// MARK: - TerminalViewDelegate bridge

/// Bridges SwiftTerm's `TerminalViewDelegate` callbacks back to `TerminalViewModel`.
///
/// SwiftTerm requires its delegate to be an `AnyObject` (class reference).
/// This lightweight bridge captures a weak reference to the view model and
/// forwards keystrokes, size changes, and other events.
final class TerminalViewDelegateBridge: NSObject, TerminalViewDelegate {
    weak var viewModel: TerminalViewModel?

    init(viewModel: TerminalViewModel) {
        self.viewModel = viewModel
    }

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        let transportData = Data(data)
        let vm = viewModel
        Task { @MainActor in
            vm?.sendToTransport(transportData)
        }
    }

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        let vm = viewModel
        Task { @MainActor in
            vm?.resizeTransport(cols: newCols, rows: newRows)
        }
    }

    func setTerminalTitle(source: TerminalView, title: String) {
        // Title changes from the remote shell. Could surface in UI later.
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        // Directory tracking for tab titles. Not wired yet.
    }

    func scrolled(source: TerminalView, position: Double) {
        // Scroll position feedback. No action needed.
    }

    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
        #if canImport(AppKit) && !targetEnvironment(macCatalyst)
        if let url = URL(string: link) {
            NSWorkspace.shared.open(url)
        }
        #elseif canImport(UIKit)
        if let url = URL(string: link) {
            UIApplication.shared.open(url)
        }
        #endif
    }

    func bell(source: TerminalView) {
        #if canImport(AppKit) && !targetEnvironment(macCatalyst)
        NSSound.beep()
        #endif
    }

    func clipboardCopy(source: TerminalView, content: Data) {
        guard let text = String(data: content, encoding: .utf8) else { return }
        #if canImport(AppKit) && !targetEnvironment(macCatalyst)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        #elseif canImport(UIKit)
        UIPasteboard.general.string = text
        #endif
    }

    func iTermContent(source: TerminalView, content: ArraySlice<UInt8>) {
        // iTerm2 OSC 1337 content. Not handled.
    }

    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {
        // Visual change notification. No action needed.
    }
}

// MARK: - Platform bridge

#if canImport(AppKit) && !targetEnvironment(macCatalyst)
import AppKit

struct SwiftTermView: NSViewRepresentable {
    let viewModel: TerminalViewModel
    let settings: SettingsStore

    final class Coordinator {
        let delegateBridge: TerminalViewDelegateBridge

        init(viewModel: TerminalViewModel) {
            self.delegateBridge = TerminalViewDelegateBridge(viewModel: viewModel)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel)
    }

    func makeNSView(context: Context) -> TerminalView {
        let hasTransport = viewModel.transport != nil

        if hasTransport {
            // SSH / remote session: use a plain TerminalView driven by the transport.
            let termView = TerminalView(frame: .zero)
            configureRemoteTerminal(termView, coordinator: context.coordinator)
            return termView
        } else {
            // Local shell: use LocalProcessTerminalView which manages its own PTY.
            let termView = LocalProcessTerminalView(frame: .zero)
            configureLocalTerminal(termView)
            return termView
        }
    }

    func updateNSView(_ termView: TerminalView, context: Context) {
        let font = NSFont.monospacedSystemFont(
            ofSize: CGFloat(settings.fontSize),
            weight: .regular
        )
        termView.font = font
    }

    private func configureRemoteTerminal(_ termView: TerminalView, coordinator: Coordinator) {
        let font = NSFont.monospacedSystemFont(
            ofSize: CGFloat(settings.fontSize),
            weight: .regular
        )
        termView.font = font
        termView.terminalDelegate = coordinator.delegateBridge
        viewModel.terminalView = termView
    }

    private func configureLocalTerminal(_ termView: LocalProcessTerminalView) {
        let font = NSFont.monospacedSystemFont(
            ofSize: CGFloat(settings.fontSize),
            weight: .regular
        )
        termView.font = font

        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        termView.startProcess(executable: shell, environment: nil)
    }
}

#elseif canImport(UIKit)
import UIKit

struct SwiftTermView: UIViewRepresentable {
    let viewModel: TerminalViewModel
    let settings: SettingsStore

    final class Coordinator {
        let delegateBridge: TerminalViewDelegateBridge

        init(viewModel: TerminalViewModel) {
            self.delegateBridge = TerminalViewDelegateBridge(viewModel: viewModel)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel)
    }

    func makeUIView(context: Context) -> TerminalView {
        let termView = TerminalView(frame: .zero)
        configureTerminal(termView, coordinator: context.coordinator)
        return termView
    }

    func updateUIView(_ termView: TerminalView, context: Context) {
        let font = UIFont.monospacedSystemFont(
            ofSize: CGFloat(settings.fontSize),
            weight: .regular
        )
        termView.font = font
    }

    private func configureTerminal(_ termView: TerminalView, coordinator: Coordinator) {
        let font = UIFont.monospacedSystemFont(
            ofSize: CGFloat(settings.fontSize),
            weight: .regular
        )
        termView.font = font
        termView.terminalDelegate = coordinator.delegateBridge
        viewModel.terminalView = termView
        _ = termView.becomeFirstResponder()
    }
}

#endif

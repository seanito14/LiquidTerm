// MobileTerminalView.swift
// iOS terminal session view — connects SSH and presents SwiftTerm.
//
// Handles iOS-specific concerns:
// - Safe area insets around the terminal
// - Software keyboard avoidance
// - Hardware keyboard passthrough
// - Reconnect banner when transport drops
//
// Data flow:
//   SessionManager → TerminalViewModel (TransportDelegate) → TerminalView.feed(byteArray:)
//   TerminalView (keystrokes) → TerminalViewDelegateBridge → TerminalViewModel → Transport.send()
//
// Copyright (c) 2026 LiquidTerm contributors — MIT License

#if os(iOS)

import SwiftUI
import UIKit
import SwiftTerm
import LiquidTermCore
import LiquidTermUI

struct MobileTerminalView: View {
    let host: HostEntry
    @ObservedObject var settings: SettingsStore
    let onDisconnect: () -> Void

    @StateObject private var viewModel = TerminalViewModel(transport: nil)
    @State private var sessionManager: SessionManager?

    var body: some View {
        VStack(spacing: 0) {
            connectionBanner

            LiquidTerminalView(settings: settings, transport: viewModel.transport)
                .padding(.horizontal, 8)
                .padding(.bottom, 4)
        }
        .task {
            await startSession()
        }
    }

    @ViewBuilder
    private var connectionBanner: some View {
        switch viewModel.connectionState {
        case .connected:
            HStack(spacing: 6) {
                Circle().fill(.green).frame(width: 6, height: 6)
                Text(host.name)
                    .font(.caption.monospaced())
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)

        case .reconnecting(let attempt):
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.mini)
                Text("Reconnecting (\(attempt))...")
                    .font(.caption.monospaced())
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(.orange.opacity(0.15))

        case .failed(let reason):
            HStack(spacing: 6) {
                Circle().fill(.red).frame(width: 6, height: 6)
                Text(reason)
                    .font(.caption.monospaced())
                    .lineLimit(1)
                Spacer()
                Button("Retry") {
                    Task { await startSession() }
                }
                .font(.caption)
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(.red.opacity(0.1))

        case .connecting:
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.mini)
                Text("Connecting to \(host.hostname)...")
                    .font(.caption.monospaced())
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)

        case .disconnected:
            EmptyView()
        }
    }

    private func startSession() async {
        let config = SessionConfig(host: host, tmuxSession: "main")
        let manager = SessionManager(config: config)

        // Wire the data flow: SessionManager → TerminalViewModel → TerminalView
        manager.delegate = viewModel
        self.sessionManager = manager

        // Give the view model the transport reference so keystrokes flow back.
        viewModel.transport = manager.transport

        do {
            try await manager.start()
            // After start(), the transport is created. Update the reference.
            viewModel.transport = manager.transport
        } catch {
            // Connection state is published via the TransportDelegate path.
        }
    }
}

#endif

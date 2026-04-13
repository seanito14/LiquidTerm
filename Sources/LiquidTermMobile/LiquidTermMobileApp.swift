// LiquidTermMobileApp.swift
// iOS/iPadOS entry point.
//
// On mobile, LiquidTerm is an SSH client first. There is no local PTY.
// The app launches into the connection picker, then opens a terminal
// session to the selected host.
//
// Copyright (c) 2026 LiquidTerm contributors — MIT License

#if os(iOS)

import SwiftUI
import LiquidTermCore
import LiquidTermUI

@main
struct LiquidTermMobileApp: App {
    @StateObject private var settings = SettingsStore()
    @StateObject private var connections = ConnectionStore()

    @State private var activeHost: HostEntry?
    @State private var showingConnections = false
    @State private var showingSettings = false

    var body: some Scene {
        WindowGroup {
            ZStack {
                LiquidGlassBackground()
                    .ignoresSafeArea()

                if let host = activeHost {
                    MobileTerminalView(
                        host: host,
                        settings: settings,
                        onDisconnect: { activeHost = nil }
                    )
                } else {
                    ConnectionSheet(store: connections) { host in
                        activeHost = host
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button {
                            showingConnections = true
                        } label: {
                            Label("Connections", systemImage: "network")
                        }

                        Button {
                            showingSettings = true
                        } label: {
                            Label("Settings", systemImage: "gearshape")
                        }

                        if activeHost != nil {
                            Divider()
                            Button(role: .destructive) {
                                activeHost = nil
                            } label: {
                                Label("Disconnect", systemImage: "xmark.circle")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .sheet(isPresented: $showingSettings) {
                NavigationStack {
                    SettingsView(settings: settings)
                        .navigationTitle("Settings")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { showingSettings = false }
                            }
                        }
                }
                .presentationDetents([.medium])
            }
            .sheet(isPresented: $showingConnections) {
                ConnectionSheet(store: connections) { host in
                    activeHost = host
                    showingConnections = false
                }
            }
        }
    }
}

#endif

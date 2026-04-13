// ConnectionSheet.swift
// Host picker — saved connections with add/edit/delete.
//
// Copyright (c) 2026 LiquidTerm contributors — MIT License

import SwiftUI
import LiquidTermCore

public struct ConnectionSheet: View {
    @ObservedObject var store: ConnectionStore
    let onConnect: (HostEntry) -> Void

    @State private var showingAdd = false

    public init(store: ConnectionStore, onConnect: @escaping (HostEntry) -> Void) {
        self.store = store
        self.onConnect = onConnect
    }

    public var body: some View {
        NavigationStack {
            Group {
                if store.hosts.isEmpty {
                    ContentUnavailableView(
                        "No Saved Hosts",
                        systemImage: "network",
                        description: Text("Add a host to connect via SSH.")
                    )
                } else {
                    List {
                        ForEach(store.hosts) { host in
                            Button {
                                onConnect(host)
                            } label: {
                                HostRow(host: host)
                            }
                            .buttonStyle(.plain)
                        }
                        .onDelete { offsets in
                            store.remove(at: offsets)
                        }
                    }
                }
            }
            .navigationTitle("Connections")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showingAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingAdd) {
                AddHostSheet(store: store)
            }
        }
    }
}

// MARK: - Host row

struct HostRow: View {
    let host: HostEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(host.name)
                .font(.headline.monospaced())
            Text("\(host.user)@\(host.hostname):\(host.port)")
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Add host sheet

struct AddHostSheet: View {
    @ObservedObject var store: ConnectionStore
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var hostname = ""
    @State private var port = "22"
    @State private var user = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Connection") {
                    TextField("Name", text: $name, prompt: Text("Mac mini"))
                    TextField("Hostname", text: $hostname, prompt: Text("100.103.194.89"))
                    TextField("Port", text: $port)
                        #if os(iOS)
                        .keyboardType(.numberPad)
                        #endif
                    TextField("User", text: $user, prompt: Text("z"))
                }
            }
            .navigationTitle("New Host")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let entry = HostEntry(
                            name: name.isEmpty ? hostname : name,
                            hostname: hostname,
                            port: UInt16(port) ?? 22,
                            user: user
                        )
                        store.add(entry)
                        dismiss()
                    }
                    .disabled(hostname.isEmpty || user.isEmpty)
                }
            }
        }
    }
}

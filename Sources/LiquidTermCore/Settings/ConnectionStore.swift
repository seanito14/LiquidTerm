// ConnectionStore.swift
// Persists saved SSH hosts as JSON in the app's support directory.
//
// Copyright (c) 2026 LiquidTerm contributors — MIT License

import Foundation
import Combine

public final class ConnectionStore: ObservableObject {
    @Published public private(set) var hosts: [HostEntry] = []

    private let fileURL: URL

    public init() {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first!.appendingPathComponent("LiquidTerm", isDirectory: true)

        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        self.fileURL = support.appendingPathComponent("hosts.json")

        let loaded = Self.load(from: fileURL)
        if loaded.isEmpty {
            self.hosts = Self.loadBundledDefaults()
        } else {
            self.hosts = loaded
        }
    }

    public func add(_ host: HostEntry) {
        hosts.append(host)
        save()
    }

    public func remove(at offsets: IndexSet) {
        for index in offsets.sorted().reversed() {
            hosts.remove(at: index)
        }
        save()
    }

    public func update(_ host: HostEntry) {
        guard let index = hosts.firstIndex(where: { $0.id == host.id }) else { return }
        hosts[index] = host
        save()
    }

    // MARK: - Persistence

    private func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(hosts) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    private static func load(from url: URL) -> [HostEntry] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([HostEntry].self, from: data)) ?? []
    }

    /// Load the bundled default-hosts.json that ships with the app.
    /// Used on first launch so the connection picker is pre-populated.
    private static func loadBundledDefaults() -> [HostEntry] {
        guard let url = Bundle.module.url(
            forResource: "default-hosts",
            withExtension: "json"
        ) else { return [] }

        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([HostEntry].self, from: data)) ?? []
    }
}

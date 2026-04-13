// SessionManager.swift
// Manages transport lifecycle, reconnection, and tmux auto-attach.
//
// The key insight for "always-on" without Mosh: when the SSH transport
// drops (iOS sleep, network switch), the tmux session on the server
// survives. SessionManager reconnects SSH and sends `tmux attach`.
//
// Copyright (c) 2026 LiquidTerm contributors — MIT License

import Foundation

/// A terminal session binding a transport to a name and optional tmux session.
public struct SessionConfig: Sendable {
    public let host: HostEntry
    public let tmuxSession: String?
    public let maxReconnectAttempts: Int
    public let reconnectDelay: TimeInterval

    public init(
        host: HostEntry,
        tmuxSession: String? = "main",
        maxReconnectAttempts: Int = 10,
        reconnectDelay: TimeInterval = 2.0
    ) {
        self.host = host
        self.tmuxSession = tmuxSession
        self.maxReconnectAttempts = maxReconnectAttempts
        self.reconnectDelay = reconnectDelay
    }
}

/// Owns a Transport, handles reconnection, and sends tmux attach on connect.
public final class SessionManager: @unchecked Sendable {
    public let config: SessionConfig
    public private(set) var transport: (any Transport)?
    public weak var delegate: TransportDelegate?

    private var reconnectTask: Task<Void, Never>?
    private var isReconnecting = false

    public init(config: SessionConfig) {
        self.config = config
    }

    /// Build the transport for this session and connect.
    public func start() async throws {
        let sshConfig = SSHConfig(host: config.host)
        let ssh = SSHTransport(config: sshConfig)
        ssh.delegate = self
        self.transport = ssh
        try await ssh.connect()
    }

    /// Cleanly tear down.
    public func stop() async {
        reconnectTask?.cancel()
        reconnectTask = nil
        await transport?.disconnect()
        transport = nil
    }

    /// Called after a successful (re)connect. If a tmux session name is
    /// configured, sends the attach-or-new command so the user lands
    /// right back where they left off.
    private func sendTmuxAttach() async {
        guard let tmux = config.tmuxSession, let transport else { return }
        let command = "tmux new-session -A -s \(tmux)\n"
        guard let data = command.data(using: .utf8) else { return }
        try? await transport.send(data)
    }

    /// Attempt to reconnect with exponential backoff.
    private func reconnect() {
        guard !isReconnecting else { return }
        isReconnecting = true

        reconnectTask = Task { [weak self] in
            guard let self else { return }
            for attempt in 1...self.config.maxReconnectAttempts {
                if Task.isCancelled { break }

                self.delegate?.transport(
                    self.transport!,
                    stateDidChange: .reconnecting(attempt: attempt)
                )

                let delay = self.config.reconnectDelay * Double(min(attempt, 5))
                try? await Task.sleep(for: .seconds(delay))
                if Task.isCancelled { break }

                do {
                    try await self.transport?.connect()
                    await self.sendTmuxAttach()
                    self.isReconnecting = false
                    return
                } catch {
                    continue
                }
            }

            self.isReconnecting = false
            self.delegate?.transport(
                self.transport!,
                stateDidChange: .failed("Reconnect failed after \(self.config.maxReconnectAttempts) attempts")
            )
        }
    }
}

// MARK: - TransportDelegate (forward + reconnect)

extension SessionManager: TransportDelegate {
    public func transport(_ transport: any Transport, didReceive data: Data) {
        delegate?.transport(transport, didReceive: data)
    }

    public func transport(_ transport: any Transport, stateDidChange state: TransportState) {
        switch state {
        case .connected:
            Task { await sendTmuxAttach() }
            delegate?.transport(transport, stateDidChange: state)

        case .failed, .disconnected:
            if !isReconnecting {
                reconnect()
            }
            delegate?.transport(transport, stateDidChange: state)

        default:
            delegate?.transport(transport, stateDidChange: state)
        }
    }
}

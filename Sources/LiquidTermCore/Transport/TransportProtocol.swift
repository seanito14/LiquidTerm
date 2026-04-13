// TransportProtocol.swift
// Defines the contract every transport backend must satisfy.
//
// Transports are the pipe between the terminal emulator (SwiftTerm) and
// the remote or local shell. SSH, Mosh, and local PTY all conform to this.
//
// Copyright (c) 2026 LiquidTerm contributors — MIT License

import Foundation

/// Connection lifecycle states.
public enum TransportState: Sendable, Equatable {
    case disconnected
    case connecting
    case connected
    case reconnecting(attempt: Int)
    case failed(String)
}

/// A saved connection target.
public struct HostEntry: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public var name: String
    public var hostname: String
    public var port: UInt16
    public var user: String
    public var authMethod: AuthMethod

    public enum AuthMethod: Codable, Sendable, Equatable {
        case key(privateKeyPath: String)
        case password
        case agent
    }

    public init(
        id: UUID = UUID(),
        name: String,
        hostname: String,
        port: UInt16 = 22,
        user: String,
        authMethod: AuthMethod = .agent
    ) {
        self.id = id
        self.name = name
        self.hostname = hostname
        self.port = port
        self.user = user
        self.authMethod = authMethod
    }
}

/// Delegate that receives bytes from the remote/local shell.
public protocol TransportDelegate: AnyObject, Sendable {
    /// Raw bytes arrived from the shell. Feed these into SwiftTerm.
    func transport(_ transport: any Transport, didReceive data: Data)

    /// Transport state changed.
    func transport(_ transport: any Transport, stateDidChange state: TransportState)
}

/// The contract every transport backend implements.
public protocol Transport: AnyObject, Sendable {
    var state: TransportState { get }
    var delegate: TransportDelegate? { get set }

    /// Open the connection. Throws on immediate failure; async failures
    /// arrive via the delegate.
    func connect() async throws

    /// Send bytes from the terminal emulator to the shell.
    func send(_ data: Data) async throws

    /// Request a terminal size change (rows x cols).
    func resize(cols: Int, rows: Int) async throws

    /// Tear down the connection.
    func disconnect() async
}

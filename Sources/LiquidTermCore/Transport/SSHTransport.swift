// SSHTransport.swift
// SSH transport powered by Citadel (pure-Swift SSH2 over SwiftNIO).
//
// This is the primary transport for iOS -> server and macOS -> server sessions.
// Uses Citadel's PTY channel for full interactive shell access.
//
// Phase 1: functional SSH with key + password auth.
// Phase 2: agent forwarding, jump hosts, port forwarding, known_hosts.
//
// Copyright (c) 2026 LiquidTerm contributors -- MIT License

import Foundation
import Citadel
import Crypto
import NIO
import NIOSSH

// MARK: - Configuration

/// SSH connection configuration.
public struct SSHConfig: Sendable {
    public let host: HostEntry
    public let terminalType: String
    public let environment: [String: String]
    public let connectTimeout: Int

    /// Password for `.password` auth. Injected by UI before connecting.
    public let password: String?

    public init(
        host: HostEntry,
        terminalType: String = "xterm-256color",
        environment: [String: String] = [:],
        connectTimeout: Int = 30,
        password: String? = nil
    ) {
        self.host = host
        self.terminalType = terminalType
        self.environment = environment
        self.connectTimeout = connectTimeout
        self.password = password
    }
}

// MARK: - Errors

/// Errors specific to the SSH transport layer.
public enum SSHTransportError: Error, Sendable, CustomStringConvertible {
    case unsupportedKeyType(String)
    case keyFileNotFound(String)
    case keyFileUnreadable(String)
    case authenticationFailed(String)
    case channelSetupFailed(String)
    case notConnected
    case alreadyConnected
    case passwordRequired

    public var description: String {
        switch self {
        case .unsupportedKeyType(let detail):
            return "Unsupported SSH key type: \(detail)"
        case .keyFileNotFound(let path):
            return "SSH key not found at \(path)"
        case .keyFileUnreadable(let path):
            return "Cannot read SSH key at \(path)"
        case .authenticationFailed(let reason):
            return "Authentication failed: \(reason)"
        case .channelSetupFailed(let reason):
            return "Channel setup failed: \(reason)"
        case .notConnected:
            return "Not connected"
        case .alreadyConnected:
            return "Already connected"
        case .passwordRequired:
            return "Password is required but was not provided"
        }
    }
}

// MARK: - Internal command channel

/// Commands sent from the public API methods into the PTY session task.
private enum PTYCommand: Sendable {
    case write(Data)
    case resize(cols: Int, rows: Int)
    case close
}

/// Sendable wrapper for values that are not formally Sendable but are
/// safe to transfer because we guarantee exclusive ownership across
/// the isolation boundary. Used to bridge Citadel types (SSHClient,
/// TTYOutput, TTYStdinWriter) into detached tasks.
private struct UncheckedTransfer<Value>: @unchecked Sendable {
    let value: Value
}

// MARK: - Transport

/// SSH transport implementation using Citadel.
///
/// Architecture: Citadel manages the NIO event loop internally.
/// On `connect()`, we establish an `SSHClient`, then open a PTY
/// session via `withPTY`. The closure runs for the lifetime of the
/// connection in a background Task. `send()` and `resize()` push
/// commands into an `AsyncStream` that the PTY task consumes.
/// Output bytes flow from Citadel's `TTYOutput` to the delegate.
public final class SSHTransport: Transport, @unchecked Sendable {
    public private(set) var state: TransportState = .disconnected
    public weak var delegate: TransportDelegate?

    private let config: SSHConfig

    /// Citadel SSH client -- nil until connected.
    private var client: SSHClient?

    /// Background task running the PTY session.
    private var sessionTask: Task<Void, Never>?

    /// Command stream for sending writes/resizes into the PTY closure.
    private var commandContinuation: AsyncStream<PTYCommand>.Continuation?

    /// Current terminal dimensions, tracked for the initial PTY request.
    private var terminalCols: Int = 80
    private var terminalRows: Int = 24

    public init(config: SSHConfig) {
        self.config = config
    }

    // MARK: - Transport protocol

    public func connect() async throws {
        guard state != .connected else {
            throw SSHTransportError.alreadyConnected
        }

        updateState(.connecting)

        do {
            let authMethod = try buildAuthMethod()

            let sshClient = try await SSHClient.connect(
                host: config.host.hostname,
                port: Int(config.host.port),
                authenticationMethod: authMethod,
                hostKeyValidator: .acceptAnything(), // TODO: known_hosts
                reconnect: .never,
                algorithms: .all,
                connectTimeout: .seconds(Int64(config.connectTimeout))
            )

            self.client = sshClient

            sshClient.onDisconnect { [weak self] in
                guard let self else { return }
                if self.state == .connected {
                    self.updateState(.failed("Connection lost"))
                }
            }

            // Build the command stream for send/resize/close.
            let (commandStream, continuation) = AsyncStream<PTYCommand>.makeStream()
            self.commandContinuation = continuation

            let ptyRequest = SSHChannelRequestEvent.PseudoTerminalRequest(
                wantReply: true,
                term: config.terminalType,
                terminalCharacterWidth: terminalCols,
                terminalRowHeight: terminalRows,
                terminalPixelWidth: 0,
                terminalPixelHeight: 0,
                terminalModes: .init([:])
            )

            let environment = config.environment.map { key, value in
                SSHChannelRequestEvent.EnvironmentRequest(
                    wantReply: false,
                    name: key,
                    value: value
                )
            }

            // Wrap non-Sendable SSHClient for transfer into the detached task.
            // After wrapping, we do not touch sshClient again in this scope
            // until the continuation resumes (at which point the detached task
            // has exclusive ownership).
            let wrappedClient = UncheckedTransfer(value: sshClient)
            let wrappedTransport = UncheckedTransfer(value: self)

            try await withCheckedThrowingContinuation { (ready: CheckedContinuation<Void, Error>) in
                self.sessionTask = Task.detached {
                    let client = wrappedClient.value
                    let transport = wrappedTransport.value

                    await SSHTransport.runPTYSession(
                        transport: transport,
                        sshClient: client,
                        ptyRequest: ptyRequest,
                        environment: environment,
                        commandStream: commandStream,
                        ready: ready
                    )
                }
            }
        } catch {
            let message = String(describing: error)
            if state == .connecting {
                updateState(.failed(message))
            }
            throw error
        }
    }

    public func send(_ data: Data) async throws {
        guard state == .connected, let continuation = commandContinuation else {
            throw SSHTransportError.notConnected
        }
        continuation.yield(.write(data))
    }

    public func resize(cols: Int, rows: Int) async throws {
        guard state == .connected, let continuation = commandContinuation else {
            throw SSHTransportError.notConnected
        }
        terminalCols = cols
        terminalRows = rows
        continuation.yield(.resize(cols: cols, rows: rows))
    }

    public func disconnect() async {
        commandContinuation?.yield(.close)
        commandContinuation?.finish()
        commandContinuation = nil

        sessionTask?.cancel()
        sessionTask = nil

        if let client {
            try? await client.close()
        }
        self.client = nil

        updateState(.disconnected)
    }

    // MARK: - PTY session loop

    /// Run the PTY session. Extracted as a static method so the detached
    /// Task closure captures only Sendable-wrapped values.
    private static func runPTYSession(
        transport: SSHTransport,
        sshClient: SSHClient,
        ptyRequest: SSHChannelRequestEvent.PseudoTerminalRequest,
        environment: [SSHChannelRequestEvent.EnvironmentRequest],
        commandStream: AsyncStream<PTYCommand>,
        ready: CheckedContinuation<Void, Error>
    ) async {
        do {
            try await sshClient.withPTY(
                ptyRequest,
                environment: environment
            ) { inbound, outbound in
                // PTY is open -- signal connect() to return.
                transport.updateState(.connected)
                ready.resume()

                // Wrap non-Sendable Citadel types for use in addTask.
                // Safety: withPTY owns exclusive access to these for the
                // closure's lifetime, and the task group does not outlive it.
                let wrappedInbound = UncheckedTransfer(value: inbound)
                let wrappedOutbound = UncheckedTransfer(value: outbound)

                await withTaskGroup(of: Void.self) { group in
                    // Output reader
                    group.addTask {
                        let stream = wrappedInbound.value
                        do {
                            for try await chunk in stream {
                                guard !Task.isCancelled else { break }
                                let bytes: Data
                                switch chunk {
                                case .stdout(let buf):
                                    bytes = Data(buf)
                                case .stderr(let buf):
                                    bytes = Data(buf)
                                }
                                if !bytes.isEmpty {
                                    transport.delegate?.transport(transport, didReceive: bytes)
                                }
                            }
                        } catch {
                            // Stream ended or errored; handled after group.
                        }
                    }

                    // Command processor
                    group.addTask {
                        let writer = wrappedOutbound.value
                        for await command in commandStream {
                            if Task.isCancelled { break }
                            switch command {
                            case .write(let data):
                                var buffer = ByteBufferAllocator().buffer(capacity: data.count)
                                buffer.writeBytes(data)
                                try? await writer.write(buffer)

                            case .resize(let cols, let rows):
                                try? await writer.changeSize(
                                    cols: cols,
                                    rows: rows,
                                    pixelWidth: 0,
                                    pixelHeight: 0
                                )

                            case .close:
                                return
                            }
                        }
                    }

                    // When either task finishes, cancel the other.
                    await group.next()
                    group.cancelAll()
                }
            }

            // withPTY returned normally -- shell exited.
            if transport.state == .connected {
                transport.updateState(.disconnected)
            }
        } catch {
            let message = String(describing: error)
            if transport.state == .connecting {
                ready.resume(throwing: error)
            } else if transport.state == .connected {
                transport.updateState(.failed(message))
            }
        }
    }

    // MARK: - Authentication

    /// Build the Citadel authentication method from our HostEntry config.
    private func buildAuthMethod() throws -> SSHAuthenticationMethod {
        let username = config.host.user

        switch config.host.authMethod {
        case .password:
            guard let password = config.password, !password.isEmpty else {
                throw SSHTransportError.passwordRequired
            }
            return .passwordBased(username: username, password: password)

        case .key(let privateKeyPath):
            return try loadKeyAuth(username: username, path: privateKeyPath)

        case .agent:
            // SSH agent forwarding is not directly supported by Citadel.
            // Fall back to the default key at ~/.ssh/id_ed25519, then
            // id_ecdsa, then id_rsa.
            let home = NSHomeDirectory()
            let candidates = [
                home + "/.ssh/id_ed25519",
                home + "/.ssh/id_ecdsa",
                home + "/.ssh/id_rsa",
            ]
            for candidate in candidates {
                if FileManager.default.fileExists(atPath: candidate) {
                    return try loadKeyAuth(username: username, path: candidate)
                }
            }
            throw SSHTransportError.keyFileNotFound(home + "/.ssh/id_ed25519")
        }
    }

    /// Parse an OpenSSH private key file and return the matching Citadel auth method.
    private func loadKeyAuth(username: String, path: String) throws -> SSHAuthenticationMethod {
        let expandedPath = (path as NSString).expandingTildeInPath

        guard FileManager.default.fileExists(atPath: expandedPath) else {
            throw SSHTransportError.keyFileNotFound(expandedPath)
        }

        guard let keyData = FileManager.default.contents(atPath: expandedPath),
              let keyString = String(data: keyData, encoding: .utf8)
        else {
            throw SSHTransportError.keyFileUnreadable(expandedPath)
        }

        let keyType = try SSHKeyDetection.detectPrivateKeyType(from: keyString)
        let rawKey = try OpenSSHKeyParser.parsePrivateKey(from: keyString)

        switch keyType {
        case .ed25519:
            let privateKey = try Curve25519.Signing.PrivateKey(rawRepresentation: rawKey)
            return .ed25519(username: username, privateKey: privateKey)

        case .ecdsaP256:
            let privateKey = try P256.Signing.PrivateKey(rawRepresentation: rawKey)
            return .p256(username: username, privateKey: privateKey)

        case .ecdsaP384:
            let privateKey = try P384.Signing.PrivateKey(rawRepresentation: rawKey)
            return .p384(username: username, privateKey: privateKey)

        case .ecdsaP521:
            let privateKey = try P521.Signing.PrivateKey(rawRepresentation: rawKey)
            return .p521(username: username, privateKey: privateKey)

        case .rsa:
            // RSA key loading requires BoringSSL BIGNUM construction that
            // Citadel handles internally but does not expose publicly.
            // RSA keys are deprecated in favor of ed25519; suggest conversion.
            throw SSHTransportError.unsupportedKeyType(
                "RSA keys are not supported. Convert to ed25519: ssh-keygen -t ed25519"
            )

        default:
            throw SSHTransportError.unsupportedKeyType(keyType.description)
        }
    }

    // MARK: - State

    private func updateState(_ newState: TransportState) {
        state = newState
        delegate?.transport(self, stateDidChange: newState)
    }
}

// MARK: - OpenSSH Private Key Parser

/// Minimal parser for unencrypted OpenSSH private key files.
///
/// Extracts raw private key bytes from the OpenSSH binary format
/// (openssh-key-v1). Supports ed25519 and ECDSA key types.
/// Does not support encrypted keys (passphrase-protected).
///
/// Reference: https://dnaeon.github.io/openssh-private-key-binary-format/
enum OpenSSHKeyParser {
    enum ParseError: Error, CustomStringConvertible {
        case invalidFormat
        case unsupportedEncryption
        case invalidChecksum
        case truncated

        var description: String {
            switch self {
            case .invalidFormat: return "Invalid OpenSSH key format"
            case .unsupportedEncryption: return "Encrypted keys are not yet supported"
            case .invalidChecksum: return "Key checksum mismatch"
            case .truncated: return "Key data is truncated"
            }
        }
    }

    /// Parse an OpenSSH private key string and return the raw private key bytes.
    static func parsePrivateKey(from keyString: String) throws -> Data {
        var cleaned = keyString.replacingOccurrences(of: "\n", with: "")
        let beginMarker = "-----BEGIN OPENSSH PRIVATE KEY-----"
        let endMarker = "-----END OPENSSH PRIVATE KEY-----"

        guard cleaned.hasPrefix(beginMarker), cleaned.hasSuffix(endMarker) else {
            throw ParseError.invalidFormat
        }

        cleaned.removeFirst(beginMarker.count)
        cleaned.removeLast(endMarker.count)

        guard let data = Data(base64Encoded: cleaned) else {
            throw ParseError.invalidFormat
        }

        var offset = 0

        // Magic: "openssh-key-v1\0"
        let magic = Array("openssh-key-v1".utf8) + [0x00]
        guard data.count > magic.count,
              Array(data[0..<magic.count]) == magic
        else {
            throw ParseError.invalidFormat
        }
        offset += magic.count

        // Cipher name (string)
        let cipherName = try readString(from: data, at: &offset)
        guard cipherName == "none" else {
            throw ParseError.unsupportedEncryption
        }

        // KDF name (string) -- skip
        _ = try readString(from: data, at: &offset)

        // KDF options (bytes) -- skip
        let kdfOptLen = try readUInt32(from: data, at: &offset)
        guard offset + Int(kdfOptLen) <= data.count else {
            throw ParseError.truncated
        }
        offset += Int(kdfOptLen)

        // Number of keys
        let numKeys = try readUInt32(from: data, at: &offset)
        guard numKeys == 1 else {
            throw ParseError.invalidFormat
        }

        // Public key blob -- skip
        let pubKeyLen = try readUInt32(from: data, at: &offset)
        guard offset + Int(pubKeyLen) <= data.count else {
            throw ParseError.truncated
        }
        offset += Int(pubKeyLen)

        // Private key section length
        let privSectionLen = try readUInt32(from: data, at: &offset)
        guard offset + Int(privSectionLen) <= data.count else {
            throw ParseError.truncated
        }

        // Check integers (must match)
        let check1 = try readUInt32(from: data, at: &offset)
        let check2 = try readUInt32(from: data, at: &offset)
        guard check1 == check2 else {
            throw ParseError.invalidChecksum
        }

        // Key type string in private section
        let keyType = try readString(from: data, at: &offset)

        switch keyType {
        case "ssh-ed25519":
            return try parseEd25519PrivateKey(from: data, at: &offset)
        case "ecdsa-sha2-nistp256", "ecdsa-sha2-nistp384", "ecdsa-sha2-nistp521":
            return try parseECDSAPrivateKey(from: data, at: &offset)
        default:
            throw ParseError.invalidFormat
        }
    }

    /// Ed25519: public key (32 bytes) + private key (64 bytes: 32-byte seed + 32-byte public).
    private static func parseEd25519PrivateKey(from data: Data, at offset: inout Int) throws -> Data {
        // Public key (32 bytes as SSH string)
        let pubLen = try readUInt32(from: data, at: &offset)
        guard offset + Int(pubLen) <= data.count else {
            throw ParseError.truncated
        }
        offset += Int(pubLen)

        // Private key (64 bytes as SSH string: 32-byte seed + 32-byte public)
        let privLen = try readUInt32(from: data, at: &offset)
        guard privLen >= 32, offset + Int(privLen) <= data.count else {
            throw ParseError.truncated
        }

        // First 32 bytes are the private key seed.
        let seed = data[offset..<(offset + 32)]
        return Data(seed)
    }

    /// ECDSA: curve identifier + public point + private scalar.
    private static func parseECDSAPrivateKey(from data: Data, at offset: inout Int) throws -> Data {
        // Curve identifier (string, e.g. "nistp256") -- skip
        _ = try readString(from: data, at: &offset)

        // Public point (string) -- skip
        let pubLen = try readUInt32(from: data, at: &offset)
        guard offset + Int(pubLen) <= data.count else {
            throw ParseError.truncated
        }
        offset += Int(pubLen)

        // Private scalar (string)
        let privLen = try readUInt32(from: data, at: &offset)
        guard offset + Int(privLen) <= data.count else {
            throw ParseError.truncated
        }

        let scalar = data[offset..<(offset + Int(privLen))]
        return Data(scalar)
    }

    // MARK: - Binary helpers

    private static func readUInt32(from data: Data, at offset: inout Int) throws -> UInt32 {
        guard offset + 4 <= data.count else { throw ParseError.truncated }
        let value = data.withUnsafeBytes { ptr in
            ptr.loadUnaligned(fromByteOffset: offset, as: UInt32.self).bigEndian
        }
        offset += 4
        return value
    }

    private static func readString(from data: Data, at offset: inout Int) throws -> String {
        let length = try readUInt32(from: data, at: &offset)
        guard offset + Int(length) <= data.count else {
            throw ParseError.truncated
        }
        let bytes = data[offset..<(offset + Int(length))]
        offset += Int(length)
        guard let str = String(data: Data(bytes), encoding: .utf8) else {
            throw ParseError.invalidFormat
        }
        return str
    }
}

// MARK: - ByteBuffer convenience

private extension Data {
    init(_ buffer: ByteBuffer) {
        var buf = buffer
        self = buf.readData(length: buf.readableBytes) ?? Data()
    }
}

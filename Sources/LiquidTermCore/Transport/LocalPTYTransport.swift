// LocalPTYTransport.swift
// Local shell transport via forkpty(). macOS and Linux only.
//
// This is the transport for "just open a local terminal" on desktop.
// iOS has no forkpty — this target is excluded on iOS via #if.
//
// Copyright (c) 2026 LiquidTerm contributors — MIT License

import Foundation

#if canImport(Darwin) || os(Linux)

#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Spawns a local shell in a pseudo-terminal.
public final class LocalPTYTransport: Transport, @unchecked Sendable {
    public private(set) var state: TransportState = .disconnected
    public weak var delegate: TransportDelegate?

    private let shellPath: String
    private var masterFD: Int32 = -1
    private var childPID: pid_t = -1
    private var readSource: DispatchSourceRead?
    private let queue = DispatchQueue(label: "dev.liquidterm.pty", qos: .userInitiated)

    public init(shell: String? = nil) {
        self.shellPath = shell ?? ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
    }

    public func connect() async throws {
        updateState(.connecting)

        var winSize = winsize(
            ws_row: 24,
            ws_col: 80,
            ws_xpixel: 0,
            ws_ypixel: 0
        )

        var fd: Int32 = -1
        let pid = forkpty(&fd, nil, nil, &winSize)

        guard pid >= 0 else {
            updateState(.failed("forkpty failed: \(errno)"))
            throw TransportError.forkFailed(errno: errno)
        }

        if pid == 0 {
            // Child — exec the shell.
            setenv("TERM", "xterm-256color", 1)
            setenv("LANG", "en_US.UTF-8", 1)
            let args: [String] = [shellPath, "-l"]
            let cArgs = args.map { strdup($0) } + [nil]
            execv(shellPath, cArgs)
            _exit(1)
        }

        // Parent — forkpty returns child PID, fd is the master side.
        self.childPID = pid
        self.masterFD = fd

        startReading()
        updateState(.connected)
    }

    public func send(_ data: Data) async throws {
        guard state == .connected, masterFD >= 0 else { return }
        data.withUnsafeBytes { buffer in
            guard let ptr = buffer.baseAddress else { return }
            write(masterFD, ptr, buffer.count)
        }
    }

    public func resize(cols: Int, rows: Int) async throws {
        guard state == .connected, masterFD >= 0 else { return }
        var ws = winsize(
            ws_row: UInt16(rows),
            ws_col: UInt16(cols),
            ws_xpixel: 0,
            ws_ypixel: 0
        )
        _ = ioctl(masterFD, TIOCSWINSZ, &ws)
    }

    public func disconnect() async {
        readSource?.cancel()
        readSource = nil
        if masterFD >= 0 {
            close(masterFD)
            masterFD = -1
        }
        if childPID > 0 {
            kill(childPID, SIGHUP)
            childPID = -1
        }
        updateState(.disconnected)
    }

    // MARK: - Private

    private func startReading() {
        let fd = masterFD
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in
            guard let self else { return }
            var buffer = [UInt8](repeating: 0, count: 8192)
            let count = read(fd, &buffer, buffer.count)
            if count > 0 {
                let data = Data(buffer[0..<count])
                self.delegate?.transport(self, didReceive: data)
            } else if count <= 0 {
                Task { await self.disconnect() }
            }
        }
        source.setCancelHandler { /* fd closed in disconnect() */ }
        source.resume()
        readSource = source
    }

    private func updateState(_ newState: TransportState) {
        state = newState
        delegate?.transport(self, stateDidChange: newState)
    }
}

public enum TransportError: Error, Sendable {
    case forkFailed(errno: Int32)
}

#endif

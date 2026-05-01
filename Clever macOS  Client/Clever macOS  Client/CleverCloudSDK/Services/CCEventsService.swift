import Foundation
import os

// MARK: - Connection State

/// Connection lifecycle for the events service. The WebSocket variant was
/// removed in the iOS rewrite; we only model polling now.
public nonisolated enum CCConnectionState: Sendable, Equatable {
    case disconnected
    case polling
    case failed(String)
}

// MARK: - Event Models

/// A platform event surfaced by the polling system. The payload is a
/// stringly-typed dictionary because the upstream API returns heterogeneous
/// shapes; we wrap values in `AnyCodable` to keep the type Sendable.
public nonisolated struct CCPlatformEvent: Sendable {
    public let id: String
    public let timestamp: Date
    public let type: String
    public let data: [String: String]

    public init(id: String, timestamp: Date, type: String, data: [String: String]) {
        self.id = id
        self.timestamp = timestamp
        self.type = type
        self.data = data
    }
}

// MARK: - Events Service (Polling Only)

/// Polling-based events service. Driven by `AppState` (Phase 2):
/// `connect()` / `disconnect()` flip the polling on and off, and the
/// service exposes an `AsyncStream` of `CCPlatformEvent`s for the UI.
///
/// The underlying transport intentionally avoids WebSockets — the iOS SDK
/// found the WS endpoint to be flaky enough that polling was preferred.
public nonisolated final class CCEventsService: Sendable {

    // MARK: - State

    private struct State: Sendable {
        var connectionState: CCConnectionState = .disconnected
        var pollingInterval: TimeInterval = 15.0
        var pollingTask: Task<Void, Never>?
        var continuations: [UUID: AsyncStream<CCPlatformEvent>.Continuation] = [:]
        var stateContinuations: [UUID: AsyncStream<CCConnectionState>.Continuation] = [:]
    }

    private let state: OSAllocatedUnfairLock<State>
    private let baseURL: String

    // MARK: - Initialization

    public init(baseURL: String) {
        self.baseURL = baseURL
        self.state = OSAllocatedUnfairLock(initialState: State())
        debugLog("ℹ️ ✅ CCEventsService initialized with polling system, base URL: \(baseURL)")
    }

    // MARK: - Public API

    /// Stream of events emitted by the polling loop. The stream completes
    /// when the service is disconnected and there are no more references.
    public var events: AsyncStream<CCPlatformEvent> {
        let lockedState = state
        return AsyncStream { continuation in
            let id = UUID()
            lockedState.withLock { (state: inout State) -> Void in
                state.continuations[id] = continuation
            }
            continuation.onTermination = { _ in
                lockedState.withLock { (state: inout State) -> Void in
                    state.continuations.removeValue(forKey: id)
                }
            }
        }
    }

    /// Stream of connection state transitions.
    public var connectionStates: AsyncStream<CCConnectionState> {
        let lockedState = state
        return AsyncStream { continuation in
            let id = UUID()
            let snapshot: CCConnectionState = lockedState.withLock { (state: inout State) -> CCConnectionState in
                state.stateContinuations[id] = continuation
                return state.connectionState
            }
            // Emit current state immediately so subscribers get an
            // initial value.
            continuation.yield(snapshot)
            continuation.onTermination = { _ in
                lockedState.withLock { (state: inout State) -> Void in
                    state.stateContinuations.removeValue(forKey: id)
                }
            }
        }
    }

    /// Read the current connection state (snapshot).
    public var connectionState: CCConnectionState {
        state.withLock { $0.connectionState }
    }

    /// Start polling for events. Idempotent.
    public func connect() {
        let shouldStart: Bool = state.withLock { state in
            guard state.pollingTask == nil else {
                debugLog("⚠️ Polling already active, ignoring connect request")
                return false
            }
            state.connectionState = .polling
            return true
        }

        guard shouldStart else { return }
        debugLog("ℹ️ 🚀 Starting polling system")
        broadcastState(.polling)

        let task = Task { [self] in
            await runPollingLoop()
        }
        state.withLock { $0.pollingTask = task }
    }

    /// Stop polling for events. Idempotent.
    public func disconnect() {
        let task: Task<Void, Never>? = state.withLock { state in
            let t = state.pollingTask
            state.pollingTask = nil
            state.connectionState = .disconnected
            return t
        }
        task?.cancel()
        if task != nil {
            debugLog("ℹ️ 🛑 Stopping polling system")
            broadcastState(.disconnected)
        }
    }

    /// Override the polling interval. Must be at least 5 seconds; values
    /// below the floor are ignored.
    public func setPollingInterval(_ interval: TimeInterval) {
        guard interval >= 5 else {
            debugLog("⚠️ Polling interval must be at least 5 seconds")
            return
        }
        let wasActive: Bool = state.withLock { state in
            state.pollingInterval = interval
            return state.pollingTask != nil
        }
        debugLog("ℹ️ ⚙️ Polling interval set to \(interval) seconds")
        // Restart the loop so it picks up the new cadence immediately.
        if wasActive {
            disconnect()
            connect()
        }
    }

    // MARK: - Polling Loop

    private func runPollingLoop() async {
        // Fire one immediate poll so subscribers don't have to wait a full
        // interval for the first tick.
        emitPlaceholderEvent()

        while !Task.isCancelled {
            let interval = state.withLock { $0.pollingInterval }
            do {
                try await Task.sleep(for: .seconds(interval))
            } catch {
                return
            }
            if Task.isCancelled { return }
            emitPlaceholderEvent()
        }
    }

    /// Emit a heartbeat event. The real polling implementation lives in
    /// AppState (Phase 2): we just notify subscribers that a tick fired so
    /// they can refresh their own data sources.
    private func emitPlaceholderEvent() {
        let event = CCPlatformEvent(
            id: UUID().uuidString,
            timestamp: Date(),
            type: "applicationStatusChanged",
            data: ["status": "polling", "timestamp": String(Date().timeIntervalSince1970)]
        )
        let conts = state.withLock { Array($0.continuations.values) }
        for cont in conts {
            cont.yield(event)
        }
    }

    private func broadcastState(_ newState: CCConnectionState) {
        let conts = state.withLock { state -> [AsyncStream<CCConnectionState>.Continuation] in
            state.connectionState = newState
            return Array(state.stateContinuations.values)
        }
        for cont in conts {
            cont.yield(newState)
        }
    }
}

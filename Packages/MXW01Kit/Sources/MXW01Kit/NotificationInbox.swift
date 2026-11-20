import Synchronization

/// Collects notifications from the transport and lets the print job wait for a specific reply.
public final class NotificationInbox: Sendable {
    enum WaitError: Error { case timedOut, disconnected, cancelled }

    private struct Waiter {
        let key: Int
        let id: UInt8
        let continuation: CheckedContinuation<PrinterNotification, Error>
    }

    private struct State {
        var pending: [UInt8: [PrinterNotification]] = [:]
        var waiters: [Waiter] = []
        var cancelledKeys: Set<Int> = []
        var nextKey = 0
        var disconnected = false
    }

    private let state = Mutex(State())

    public init() {}

    /// Feed transport events in here.
    public func handle(_ event: TransportEvent) {
        switch event {
        case .notification(let bytes):
            guard let note = PrinterNotification(bytes: bytes) else { return }
            let waiter: Waiter? = state.withLock { state in
                if let index = state.waiters.firstIndex(where: { $0.id == note.id }) {
                    return state.waiters.remove(at: index)
                }
                state.pending[note.id, default: []].append(note)
                return nil
            }
            waiter?.continuation.resume(returning: note)
        case .disconnected:
            let waiters = state.withLock { state in
                state.disconnected = true
                defer { state.waiters = [] }
                return state.waiters
            }
            waiters.forEach { $0.continuation.resume(throwing: WaitError.disconnected) }
        }
    }

    /// Call after connecting: forgets old replies and the disconnected state.
    public func reset() {
        state.withLock { $0 = State() }
    }

    /// Drops any reply with this ID that arrived before the command was sent.
    func discard(_ id: CommandID) {
        state.withLock { _ = $0.pending.removeValue(forKey: id.rawValue) }
    }

    func next(_ id: CommandID, timeout: Duration) async throws -> PrinterNotification {
        try await withThrowingTaskGroup(of: PrinterNotification?.self) { group in
            group.addTask { try await self.wait(for: id.rawValue) }
            group.addTask {
                try await Task.sleep(for: timeout)
                return nil
            }
            defer { group.cancelAll() }
            guard let note = try await group.next() ?? nil else { throw WaitError.timedOut }
            return note
        }
    }

    private func wait(for id: UInt8) async throws -> PrinterNotification {
        let key = state.withLock { state in
            defer { state.nextKey += 1 }
            return state.nextKey
        }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let immediate: Result<PrinterNotification, Error>? = state.withLock { state in
                    if state.cancelledKeys.remove(key) != nil { return .failure(WaitError.cancelled) }
                    if state.disconnected { return .failure(WaitError.disconnected) }
                    if var queue = state.pending[id], !queue.isEmpty {
                        let note = queue.removeFirst()
                        state.pending[id] = queue
                        return .success(note)
                    }
                    state.waiters.append(Waiter(key: key, id: id, continuation: continuation))
                    return nil
                }
                if let immediate { continuation.resume(with: immediate) }
            }
        } onCancel: {
            let waiter: Waiter? = state.withLock { state in
                if let index = state.waiters.firstIndex(where: { $0.key == key }) {
                    return state.waiters.remove(at: index)
                }
                state.cancelledKeys.insert(key)
                return nil
            }
            waiter?.continuation.resume(throwing: WaitError.cancelled)
        }
    }
}

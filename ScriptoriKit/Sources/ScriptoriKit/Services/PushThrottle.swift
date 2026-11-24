import Foundation

/// Sends the latest of a stream of changes at most once per `interval`, however many were
/// made in between: the first change after a send starts the clock, later ones only replace
/// what will be sent when it runs out. `flush()` sends straight away (leaving the app);
/// `drop()` forgets what is waiting (the thing it described is gone).
///
/// The reader's reading position changes with every card and a check-in draft with every
/// keystroke, and each send is a billed write; the other devices only need to catch up
/// within the interval, or at once when this one is put down.
@MainActor
public final class PushThrottle<Value: Sendable> {
    private let interval: Duration
    private let sleep: @Sendable (Duration) async throws -> Void
    private let send: @MainActor (Value) async -> Void
    private var pending: Value?
    private var timer: Task<Void, Never>?
    /// Which timer is current, so one that had already woken when it was cancelled can't cut
    /// short the next.
    private var generation = 0

    public convenience init(interval: Duration, send: @escaping @MainActor (Value) async -> Void) {
        self.init(interval: interval, sleep: { try await Task.sleep(for: $0) }, send: send)
    }

    /// - Parameter sleep: Waits out the interval; replaceable so tests needn't wait.
    public init(
        interval: Duration,
        sleep: @escaping @Sendable (Duration) async throws -> Void,
        send: @escaping @MainActor (Value) async -> Void
    ) {
        self.interval = interval
        self.sleep = sleep
        self.send = send
    }

    /// Whether something is waiting to be sent.
    public var hasPending: Bool { pending != nil }

    public func queue(_ value: Value) {
        pending = value
        guard timer == nil else { return }
        generation += 1
        let mine = generation
        timer = Task { [weak self, interval, sleep] in
            do { try await sleep(interval) } catch { return }
            await self?.timerFired(mine)
        }
    }

    /// Sends what is waiting, if anything, without waiting out the interval.
    public func flush() async {
        timer?.cancel()
        timer = nil
        guard let value = pending else { return }
        pending = nil
        await send(value)
    }

    public func drop() {
        timer?.cancel()
        timer = nil
        pending = nil
    }

    /// Forgets what is waiting if `shouldDrop` says so: the account has since been given
    /// something newer, which sending this would overwrite.
    public func dropPending(if shouldDrop: (Value) -> Bool) {
        guard let value = pending, shouldDrop(value) else { return }
        drop()
    }

    private func timerFired(_ fired: Int) async {
        guard fired == generation, timer != nil else { return }
        await flush()
    }
}

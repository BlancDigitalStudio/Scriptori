import Foundation
import Testing
@testable import ScriptoriKit

/// A clock the test winds by hand: `sleep` waits until `elapse()` is called, or throws when
/// cancelled, like `Task.sleep`.
private final class ManualSleep: @unchecked Sendable {
    private let lock = NSLock()
    private var nextID = 0
    private var waiters: [Int: CheckedContinuation<Void, Error>] = [:]
    private var cancelled: Set<Int> = []

    func sleep(_ duration: Duration) async throws {
        let id = newID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                wait(id, continuation)
            }
        } onCancel: {
            cancel(id)
        }
    }

    /// The interval runs out for everything waiting on it. A sleep that has started but not yet
    /// registered is waited for first, so the timer is never missed.
    func elapse() async {
        for _ in 0..<1000 {
            if lock.withLock({ !waiters.isEmpty }) { break }
            await Task.yield()
        }
        let all = lock.withLock { () -> [CheckedContinuation<Void, Error>] in
            defer { waiters = [:] }
            return Array(waiters.values)
        }
        for continuation in all { continuation.resume() }
    }

    private func newID() -> Int {
        lock.withLock {
            nextID += 1
            return nextID
        }
    }

    private func wait(_ id: Int, _ continuation: CheckedContinuation<Void, Error>) {
        let alreadyCancelled = lock.withLock { () -> Bool in
            if cancelled.contains(id) { return true }
            waiters[id] = continuation
            return false
        }
        if alreadyCancelled { continuation.resume(throwing: CancellationError()) }
    }

    private func cancel(_ id: Int) {
        let continuation = lock.withLock { () -> CheckedContinuation<Void, Error>? in
            cancelled.insert(id)
            return waiters.removeValue(forKey: id)
        }
        continuation?.resume(throwing: CancellationError())
    }
}

@MainActor
private final class Sent {
    var values: [Int] = []
}

/// Lets the timer task start, or finish, before the test looks.
private func settle() async {
    for _ in 0..<30 { await Task.yield() }
}

@MainActor
struct PushThrottleTests {
    private func makeThrottle(_ clock: ManualSleep, _ sent: Sent) -> PushThrottle<Int> {
        PushThrottle<Int>(interval: .seconds(30), sleep: { try await clock.sleep($0) }, send: { sent.values.append($0) })
    }

    @Test func manyChangesInOneIntervalSendOnlyTheLatest() async {
        let clock = ManualSleep(), sent = Sent()
        let throttle = makeThrottle(clock, sent)
        for value in 1...5 { throttle.queue(value) }
        await settle()
        #expect(sent.values.isEmpty)

        await clock.elapse()
        await settle()
        #expect(sent.values == [5])
        #expect(!throttle.hasPending)
    }

    @Test func aChangeAfterASendStartsANewInterval() async {
        let clock = ManualSleep(), sent = Sent()
        let throttle = makeThrottle(clock, sent)
        throttle.queue(1)
        await settle()
        await clock.elapse()
        await settle()

        throttle.queue(2)
        throttle.queue(3)
        await settle()
        #expect(sent.values == [1])
        await clock.elapse()
        await settle()
        #expect(sent.values == [1, 3])
    }

    @Test func flushSendsAtOnceAndTheTimerDoesNotSendItAgain() async {
        let clock = ManualSleep(), sent = Sent()
        let throttle = makeThrottle(clock, sent)
        throttle.queue(1)
        throttle.queue(2)
        await settle()

        await throttle.flush()
        #expect(sent.values == [2])
        await clock.elapse()
        await settle()
        #expect(sent.values == [2])
    }

    @Test func flushWithNothingWaitingSendsNothing() async {
        let clock = ManualSleep(), sent = Sent()
        let throttle = makeThrottle(clock, sent)
        await throttle.flush()
        #expect(sent.values.isEmpty)
    }

    @Test func aChangeAfterAFlushGetsAFullIntervalOfItsOwn() async {
        let clock = ManualSleep(), sent = Sent()
        let throttle = makeThrottle(clock, sent)
        throttle.queue(1)
        await settle()
        await throttle.flush()

        throttle.queue(2)
        await settle()
        #expect(sent.values == [1])
        await clock.elapse()
        await settle()
        #expect(sent.values == [1, 2])
    }

    @Test func droppedChangesAreNeverSent() async {
        let clock = ManualSleep(), sent = Sent()
        let throttle = makeThrottle(clock, sent)
        throttle.queue(1)
        await settle()
        throttle.drop()
        #expect(!throttle.hasPending)

        await clock.elapse()
        await settle()
        await throttle.flush()
        #expect(sent.values.isEmpty)
    }

    @Test func pendingChangesCanBeDroppedOnlyWhenTheConditionHolds() async {
        let clock = ManualSleep(), sent = Sent()
        let throttle = makeThrottle(clock, sent)
        throttle.queue(4)
        await settle()

        throttle.dropPending { $0 > 10 }
        #expect(throttle.hasPending)
        throttle.dropPending { $0 < 10 }
        #expect(!throttle.hasPending)

        await clock.elapse()
        await settle()
        #expect(sent.values.isEmpty)

        // Nothing waiting: the condition isn't even asked.
        throttle.dropPending { _ in Issue.record("asked with nothing pending"); return true }
    }
}

import Foundation

// AsyncStream-based timer. Replaces Combine's `Timer.publish(every:on:in:)`
// pattern. Use:
//
//   let timer = AsyncTimer(every: .seconds(15))
//   for await _ in timer.stream {
//       try Task.checkCancellation()
//       await poll()
//   }
//
// Cancellation: drop the AsyncStream's continuation by ending the Task that
// consumes it. The timer task stops on its own when the stream is closed.
public nonisolated struct AsyncTimer: Sendable {
    public let stream: AsyncStream<Date>

    public init(every interval: Duration) {
        self.stream = AsyncStream { continuation in
            let task = Task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: interval)
                    if Task.isCancelled { break }
                    continuation.yield(Date())
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

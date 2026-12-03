import Foundation
import MetricKit
import os.lock

/// Apple's MetricKit delivers crash, hang, launch and disk-write reports about once a day, for the last run of the app.
/// This collects them for the project's own server. No third-party kit, no account, no song or group data.
final class DiagnosticsCollector: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    private let queue: DiagnosticsQueue
    private let uploader: DiagnosticsUploader
    private let signedIn: @Sendable () -> Bool
    private let appVersion: String
    private let flushLock = OSAllocatedUnfairLock(initialState: FlushStateValue())

    init(queue: DiagnosticsQueue = .standard, baseURL: @escaping @Sendable () -> URL, signedIn: @escaping @Sendable () -> Bool, bundle: Bundle = .main) {
        self.queue = queue
        self.uploader = DiagnosticsUploader(queue: queue, baseURL: baseURL)
        self.signedIn = signedIn
        let short = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        self.appVersion = "\(short) (\(build))"
        super.init()
    }

    func start() {
        MXMetricManager.shared.add(self)
        // Reports from an earlier launch that could not be sent yet.
        flush()
    }

    /// Sends waiting reports when a person is signed in; Just me keeps everything on the device.
    func flush() {
        guard signedIn() else { return }

        let shouldFlush = flushLock.withLock { state in
            if state.flushInFlight {
                state.flushRequested = true
                return false
            }
            state.flushInFlight = true
            state.flushRequested = false
            return true
        }

        guard shouldFlush else { return }

        let uploader = uploader
        Task.detached(priority: .background) {
            await uploader.flush()
            let shouldFlushAgain = self.flushLock.withLock { state in
                let needsAnother = state.flushRequested
                state.flushInFlight = false
                return needsAnother
            }
            if shouldFlushAgain {
                self.flush()
            }
        }
    }

    func didReceive(_ payloads: [MXMetricPayload]) {
        file(.metric, payloads.map { payload in { payload.jsonRepresentation() } })
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        file(.diagnostic, payloads.map { payload in { payload.jsonRepresentation() } })
    }

    /// Queues a report for each payload's JSON, then sends what is waiting. MetricKit calls in on its own dispatch queue, whose
    /// thread has a 512 KB stack, and a crash with a deep call stack made reading and writing its JSON overflow that stack and
    /// crash the app again (issue #976). Making MetricKit's own JSON walks the same nesting, so the JSON is made and turned into
    /// reports on a thread with room for them.
    func file(_ kind: DiagnosticsReport.Kind, _ payloads: [() -> Data]) {
        let appVersion = appVersion
        let bodies = LargeStackThread.run {
            payloads.compactMap { DiagnosticsReport.body(kind: kind, json: $0(), appVersion: appVersion) }
        }
        for body in bodies { queue.add(body) }
        flush()
    }
}

/// Runs work on a new thread with a large stack and waits for it.
enum LargeStackThread {
    /// The deepest report `DiagnosticsReport.body` keeps needs a little over 1 MB. The rest is room for MetricKit's own JSON writer,
    /// which walks the whole call stack before `DiagnosticsReport.capped` can cut it.
    static let stackSize = 16 * 1024 * 1024

    static func run<Result>(_ work: @escaping () -> Result) -> Result {
        let handoff = Handoff(work)
        let thread = Thread { handoff.run() }
        thread.stackSize = stackSize
        thread.start()
        handoff.finished.wait()
        return handoff.result!
    }

    /// The thread writes `result` before it signals `finished`, and the caller reads it only after waiting for that signal,
    /// so the semaphore orders every access; that is why it can cross to the thread unchecked.
    private final class Handoff<Value>: @unchecked Sendable {
        let work: () -> Value
        var result: Value?
        let finished = DispatchSemaphore(value: 0)

        init(_ work: @escaping () -> Value) { self.work = work }

        func run() {
            result = work()
            finished.signal()
        }
    }
}

private struct FlushStateValue {
    var flushInFlight = false
    var flushRequested = false
}

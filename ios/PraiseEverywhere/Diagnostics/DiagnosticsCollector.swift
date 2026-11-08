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
        for payload in payloads {
            if let body = DiagnosticsReport.body(kind: .metric, json: payload.jsonRepresentation(), appVersion: appVersion) { queue.add(body) }
        }
        flush()
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads {
            if let body = DiagnosticsReport.body(kind: .diagnostic, json: payload.jsonRepresentation(), appVersion: appVersion) { queue.add(body) }
        }
        flush()
    }
}

private struct FlushStateValue {
    var flushInFlight = false
    var flushRequested = false
}

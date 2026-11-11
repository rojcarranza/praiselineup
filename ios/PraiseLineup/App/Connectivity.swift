import Foundation
import Network
import Observation

/// Whether the device has a network path. This Sunday shows the offline banner from it; nothing on Sunday needs the network
/// (tech spec principle 3). `-plState offline=1` forces it for pictures and tests.
@Observable
@MainActor
final class Connectivity {
    static let shared = Connectivity()

    private(set) var pathIsDown = false
    var forcedOffline: Bool?
    private var monitor: NWPathMonitor?

    var isOffline: Bool { forcedOffline ?? pathIsDown }

    func start() {
        guard monitor == nil else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { path in
            let down = path.status != .satisfied
            Task { @MainActor in self.pathIsDown = down }
        }
        monitor.start(queue: DispatchQueue(label: "praiselineup.connectivity"))
        self.monitor = monitor
    }
}

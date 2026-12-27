// The part of ActivityKit the app's Live Activity code names, since the Mac has no Live Activities. A replay hands `StageActivity` a Lock Screen of its own.

public protocol ActivityAttributes: Codable, Sendable { associatedtype ContentState: Codable, Hashable, Sendable }

public struct ActivityContent<State: Sendable>: Sendable {
    public init(state: State, staleDate: Never?) {}
}

public enum ActivityUIDismissalPolicy: Sendable { case immediate }

public struct ActivityAuthorizationInfo {
    public init() {}
    public var areActivitiesEnabled: Bool { false }
}

public struct Activity<Attributes: ActivityAttributes>: Sendable {
    public var id: String
    public static var activities: [Activity<Attributes>] { [] }
    public static func request(attributes: Attributes, content: ActivityContent<Attributes.ContentState>) throws -> Activity { Activity(id: "") }
    public func update(_ content: ActivityContent<Attributes.ContentState>) async {}
    public func end(_ content: ActivityContent<Attributes.ContentState>?, dismissalPolicy: ActivityUIDismissalPolicy) async {}
}

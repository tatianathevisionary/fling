/// The TV's own volume, as RemoteSetVolumeLevel reports it.
public struct TVVolume: Equatable, Sendable {
    public let level: Int
    public let max: Int
    public let muted: Bool
}

/// One decision of the volume walk: the remote protocol has no "set level",
/// so the slider reaches a level with VOLUME_UP / VOLUME_DOWN presses.
public enum TVVolumeWalk {
    public enum Step: Equatable, Sendable { case done, press(up: Bool) }

    /// Upper bound on presses for one drag; each press also has its own deadline.
    public static let maxPresses = 200

    /// `previousUp` is the direction of the last press. A TV that moves more
    /// than one unit per press can step over a level it can't land on; turning
    /// back would bounce around it, so the walk stops where it crossed.
    public static func next(now: Int, target: Int, previousUp: Bool?) -> Step {
        if now == target { return .done }
        let up = target > now
        if let previousUp, previousUp != up { return .done }
        return .press(up: up)
    }
}

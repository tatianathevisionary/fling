/// What a Mac key does while the panel holds the keyboard. Pure, so the rules
/// are tested; `KeyRemote` only turns key codes into `Key` and runs the result.
public enum RemoteKeyMap {
    public enum Key: Equatable, Sendable {
        case up, down, left, right, ok, back, home, volumeUp, volumeDown, space
    }

    public enum Action: Equatable, Sendable {
        case tvKey(Int32)
        case seek(forward: Bool)
        case playPause
        /// Consumed and dropped: a held key that must not repeat.
        case swallow
        /// Not ours: the event goes on to the panel.
        case ignore
    }

    /// Held arrows and volume keys repeat on the TV. Everything else fires
    /// once, and seeking never repeats: each seek is a `catt` process.
    static let repeatsOnTV: Set<Key> = [.up, .down, .left, .right, .volumeUp, .volumeDown]

    public static func action(for key: Key, shift: Bool, isRepeat: Bool,
                              casting: Bool, paired: Bool) -> Action {
        if isRepeat && !repeatsOnTV.contains(key) { return .swallow }
        let horizontal = key == .left || key == .right
        if casting && shift && horizontal {
            return isRepeat ? .swallow : .seek(forward: key == .right)
        }
        if paired {
            switch key {
            case .up: return .tvKey(ATVKeyCode.dpadUp)
            case .down: return .tvKey(ATVKeyCode.dpadDown)
            case .left: return .tvKey(ATVKeyCode.dpadLeft)
            case .right: return .tvKey(ATVKeyCode.dpadRight)
            case .ok: return .tvKey(ATVKeyCode.dpadCenter)
            case .back: return .tvKey(ATVKeyCode.back)
            case .home: return .tvKey(ATVKeyCode.home)
            case .volumeUp: return .tvKey(ATVKeyCode.volumeUp)
            case .volumeDown: return .tvKey(ATVKeyCode.volumeDown)
            case .space: return casting ? .playPause : .tvKey(ATVKeyCode.dpadCenter)
            }
        }
        if casting {   // no remote yet: the keys drive the cast instead
            if horizontal { return isRepeat ? .swallow : .seek(forward: key == .right) }
            if key == .space { return .playPause }
        }
        return .ignore
    }
}

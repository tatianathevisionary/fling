/// What a Mac key does while the panel holds the keyboard. Pure, so the rules
/// are tested; `KeyRemote` only turns key codes into `Key` and runs the result.
public enum RemoteKeyMap {
    public enum Key: Equatable, Sendable {
        case up, down, left, right, ok, back, home, volumeUp, volumeDown, space
    }

    public enum Action: Equatable, Sendable {
        case tvKey(Int32)
        /// Not paired: AppState tries once if the TV may still trust this Mac,
        /// otherwise tells the user to pair.
        case tvKeyUnpaired(Int32)
        case seek(forward: Bool)
        case playPause
        /// Consumed and dropped: a held key that must not repeat.
        case swallow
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
        if key == .space && casting { return .playPause }
        if paired { return .tvKey(code(for: key)) }
        if casting && horizontal {   // no remote yet: ← / → drive the cast instead
            return isRepeat ? .swallow : .seek(forward: key == .right)
        }
        return .tvKeyUnpaired(code(for: key))
    }

    static func code(for key: Key) -> Int32 {
        switch key {
        case .up: return ATVKeyCode.dpadUp
        case .down: return ATVKeyCode.dpadDown
        case .left: return ATVKeyCode.dpadLeft
        case .right: return ATVKeyCode.dpadRight
        case .ok, .space: return ATVKeyCode.dpadCenter
        case .back: return ATVKeyCode.back
        case .home: return ATVKeyCode.home
        case .volumeUp: return ATVKeyCode.volumeUp
        case .volumeDown: return ATVKeyCode.volumeDown
        }
    }
}

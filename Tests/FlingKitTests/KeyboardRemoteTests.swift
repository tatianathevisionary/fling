import XCTest
@testable import FlingKit

final class RemoteKeyMapTests: XCTestCase {
    private func act(_ key: RemoteKeyMap.Key, shift: Bool = false, isRepeat: Bool = false,
                     casting: Bool = false, paired: Bool = false) -> RemoteKeyMap.Action {
        RemoteKeyMap.action(for: key, shift: shift, isRepeat: isRepeat, casting: casting, paired: paired)
    }

    func test_paired_keys_drive_the_tv() {
        XCTAssertEqual(act(.up, paired: true), .tvKey(ATVKeyCode.dpadUp))
        XCTAssertEqual(act(.ok, paired: true), .tvKey(ATVKeyCode.dpadCenter))
        XCTAssertEqual(act(.back, paired: true), .tvKey(ATVKeyCode.back))
        XCTAssertEqual(act(.home, paired: true), .tvKey(ATVKeyCode.home))
        XCTAssertEqual(act(.volumeDown, paired: true), .tvKey(ATVKeyCode.volumeDown))
        XCTAssertEqual(act(.space, paired: true), .tvKey(ATVKeyCode.dpadCenter))
    }

    func test_held_arrows_and_volume_repeat_on_the_tv() {
        XCTAssertEqual(act(.left, isRepeat: true, paired: true), .tvKey(ATVKeyCode.dpadLeft))
        XCTAssertEqual(act(.volumeUp, isRepeat: true, paired: true), .tvKey(ATVKeyCode.volumeUp))
    }

    func test_held_ok_back_home_space_fire_once() {
        for key: RemoteKeyMap.Key in [.ok, .back, .home, .space] {
            XCTAssertEqual(act(key, isRepeat: true, paired: true), .swallow, "\(key)")
        }
    }

    func test_space_pauses_while_casting() {
        XCTAssertEqual(act(.space, casting: true, paired: true), .playPause)
        XCTAssertEqual(act(.space, casting: true), .playPause)
    }

    func test_shift_arrows_seek_while_casting_and_never_repeat() {
        XCTAssertEqual(act(.right, shift: true, casting: true, paired: true), .seek(forward: true))
        XCTAssertEqual(act(.left, shift: true, casting: true), .seek(forward: false))
        XCTAssertEqual(act(.left, shift: true, isRepeat: true, casting: true, paired: true), .swallow)
    }

    /// Each seek is a `catt` process; holding ← must not start one per key repeat.
    func test_unpaired_casting_arrows_seek_once_when_held() {
        XCTAssertEqual(act(.left, casting: true), .seek(forward: false))
        XCTAssertEqual(act(.left, isRepeat: true, casting: true), .swallow)
        XCTAssertEqual(act(.right, isRepeat: true, casting: true), .swallow)
    }

    /// Unpaired, keys go to AppState, which tries once if the TV may still
    /// trust this Mac and otherwise says to pair (never sent blindly).
    func test_unpaired_keys_take_the_unpaired_path() {
        XCTAssertEqual(act(.up), .tvKeyUnpaired(ATVKeyCode.dpadUp))
        XCTAssertEqual(act(.space), .tvKeyUnpaired(ATVKeyCode.dpadCenter))
        XCTAssertEqual(act(.up, casting: true), .tvKeyUnpaired(ATVKeyCode.dpadUp))
        XCTAssertEqual(act(.up, isRepeat: true), .tvKeyUnpaired(ATVKeyCode.dpadUp))
        XCTAssertEqual(act(.home, isRepeat: true), .swallow)
    }
}

final class TVVolumeWalkTests: XCTestCase {
    func test_presses_toward_the_target() {
        XCTAssertEqual(TVVolumeWalk.next(now: 10, target: 15, previousUp: nil), .press(up: true))
        XCTAssertEqual(TVVolumeWalk.next(now: 15, target: 10, previousUp: false), .press(up: false))
    }

    func test_stops_on_the_target() {
        XCTAssertEqual(TVVolumeWalk.next(now: 12, target: 12, previousUp: true), .done)
    }

    /// A TV that moves 2 per press goes 10 → 12 → 14 toward 13; turning back
    /// would bounce between 12 and 14 until the press limit.
    func test_stops_where_a_coarse_step_crossed_the_target() {
        XCTAssertEqual(TVVolumeWalk.next(now: 14, target: 13, previousUp: true), .done)
        XCTAssertEqual(TVVolumeWalk.next(now: 12, target: 13, previousUp: false), .done)
    }
}

final class FrontmostAppTrackerTests: XCTestCase {
    private let fling = "com.example.fling"

    func test_another_app_in_front_is_reported_as_is() {
        XCTAssertEqual(FrontmostAppTracker.pick(current: "com.google.Chrome", own: fling,
                                                lastOther: "com.apple.Safari"), "com.google.Chrome")
    }

    /// The panel activates Fling to take the keyboard; the resolver must still
    /// see the browser the user came from.
    func test_fling_in_front_reports_the_app_before_it() {
        XCTAssertEqual(FrontmostAppTracker.pick(current: fling, own: fling,
                                                lastOther: "com.apple.Safari"), "com.apple.Safari")
    }

    func test_nothing_known_stays_unknown() {
        XCTAssertNil(FrontmostAppTracker.pick(current: fling, own: fling, lastOther: nil))
        XCTAssertNil(FrontmostAppTracker.pick(current: nil, own: fling, lastOther: nil))
    }
}

final class VolumeMessageBoundsTests: XCTestCase {
    /// A level of 2^63 from the network clamps instead of trapping.
    func test_oversized_volume_varint_does_not_crash() throws {
        // remote_set_volume_level(50){ volume_max=100, volume_level=2^63 }
        let msg = try ATVRemoteMessage.parse(ATVTestHex.data("92030d30643880808080808080808001"))
        XCTAssertEqual(msg.volume?.level, Int.max)
        XCTAssertEqual(msg.volume?.max, 100)
    }
}

import Testing

@testable import FaceAnimation

@Suite("A bust's director")
struct BustDirectorTests {
    private let frameTime = 1.0 / 60

    /// What the director does over `seconds` of the same signal: the scenes, frame after frame, with their time.
    private func hold(
        _ director: inout BustDirector, seconds: Double, voiced: Bool, from start: Double = 0
    ) -> [(time: Double, scene: BustDirector.Scene)] {
        (0..<Int((seconds / frameTime).rounded())).map {
            (start + Double($0 + 1) * frameTime, director.update(dt: frameTime, aiVoiced: voiced))
        }
    }

    /// A conversation of `seconds`: phrases of 1 to 3 s, pauses of 0.2 to 1.2 s, and now and then a long silence.
    private func converse(_ director: inout BustDirector, seconds: Double) -> [(
        time: Double, scene: BustDirector.Scene
    )] {
        var scenes: [(time: Double, scene: BustDirector.Scene)] = []
        var time = 0.0
        var round = 0
        while time < seconds {
            let phrase = 1 + Double(round % 3)
            let pause = round % 7 == 6 ? 12 : 0.2 + Double(round % 5) * 0.25
            scenes += hold(&director, seconds: phrase, voiced: true, from: time)
            scenes += hold(&director, seconds: pause, voiced: false, from: time + phrase)
            time += phrase + pause
            round += 1
        }
        return scenes
    }

    @Test("within the hour, phrases and silences keep the pose at rest")
    func rests() {
        var director = BustDirector(poses: 5, gestures: [(pose: 1, duration: 3)], seed: 7)
        let scenes = converse(&director, seconds: 600)
        #expect(scenes.allSatisfy { $0.scene.pose == 0 && $0.scene.gesture == nil })
    }

    @Test("once an hour, between two phrases, another pose for a minute, then the rest again")
    func awhile() throws {
        var director = BustDirector(poses: 3, gestures: [], seed: 7)
        // Speaking on and on: 3 s phrases, 0.5 s pauses.
        var scenes: [(time: Double, scene: BustDirector.Scene)] = []
        var time = 0.0
        while time < BustDirector.restFor + 2 * BustDirector.awayFor {
            scenes += hold(&director, seconds: 3, voiced: true, from: time)
            scenes += hold(&director, seconds: 0.5, voiced: false, from: time + 3)
            time += 3.5
        }
        let away = try #require(scenes.first { $0.scene.pose != 0 })
        #expect(away.time >= BustDirector.restFor && away.time < BustDirector.restFor + 3.5)
        // At a phrase's end, never inside it.
        #expect(away.time.truncatingRemainder(dividingBy: 3.5) >= 3 + BustDirector.phraseEnd - frameTime)
        let back = try #require(scenes.first { $0.time > away.time && $0.scene.pose == 0 })
        #expect(back.time - away.time >= BustDirector.awayFor && back.time - away.time < BustDirector.awayFor + 3.5)
        #expect(
            Set(scenes.filter { $0.time > away.time && $0.time < back.time }.map(\.scene.pose)) == [away.scene.pose])
    }

    @Test("in silence, the pose makes its gesture, which plays to its end, the voice back or not")
    func gesture() {
        var director = BustDirector(poses: 2, gestures: [(pose: 0, duration: 4)], seed: 7)
        var time = 0.0
        var scene = director.update(dt: frameTime, aiVoiced: false)
        while scene.gesture == nil, time < 8 {
            time += frameTime
            scene = director.update(dt: frameTime, aiVoiced: false)
        }
        #expect(time >= BustDirector.quietBeforeGesture - frameTime)
        #expect(scene.gesture == 0 && scene.pose == 0)
        // The voice comes back under the gesture: it goes on to its end, the pose holds.
        let speaking = hold(&director, seconds: 5, voiced: true)
        let under = speaking.prefix { $0.scene.gesture != nil }
        #expect(abs(Double(under.count) * frameTime - 4) < 2 * frameTime)
        #expect(under.allSatisfy { $0.scene.gesture == 0 && $0.scene.pose == 0 })
        #expect(speaking.last?.scene.gesture == nil)
        // The next waits its gap of silence.
        let quiet = hold(&director, seconds: 40, voiced: false)
        let next = quiet.first { $0.scene.gesture != nil }
        #expect(next.map { $0.time >= 2 + BustDirector.quietBeforeGesture } == true)
    }

    @Test("a pose at rest without gestures holds still in silence")
    func still() {
        var director = BustDirector(poses: 3, gestures: [(pose: 2, duration: 3)], seed: 7)
        let quiet = hold(&director, seconds: 120, voiced: false)
        #expect(quiet.allSatisfy { $0.scene.pose == 0 && $0.scene.gesture == nil })
    }

    @Test("the rest most of the time, a minute away each hour, and nothing changes under a gesture")
    func invariants() {
        var director = BustDirector(
            poses: 5,
            gestures: [(pose: 0, duration: 4), (pose: 0, duration: 4), (pose: 1, duration: 4), (pose: 2, duration: 4)],
            seed: 3)
        let scenes = converse(&director, seconds: 2.5 * BustDirector.restFor)
        var poseSince = 0.0
        var gestures = 0
        var aways: [Int] = []
        for (previous, next) in zip(scenes, scenes.dropFirst()) {
            if next.scene.pose != previous.scene.pose {
                let held = next.time - poseSince
                if previous.scene.pose == 0 {
                    #expect(held >= BustDirector.restFor - frameTime, "an hour at rest")
                    aways.append(next.scene.pose)
                } else {
                    #expect(next.scene.pose == 0, "back to rest")
                    #expect(held >= BustDirector.awayFor - frameTime && held < BustDirector.awayFor + 15, "a minute")
                }
                #expect(previous.scene.gesture == nil, "never under a gesture")
                poseSince = next.time
            }
            if next.scene.gesture != nil, previous.scene.gesture == nil {
                gestures += 1
                #expect(next.time - poseSince >= BustDirector.settle - frameTime)
            }
        }
        #expect(aways.count == 2 && aways.allSatisfy { $0 != 0 })
        let resting = Double(scenes.filter { $0.scene.pose == 0 }.count) / Double(scenes.count)
        #expect(resting > 0.95)
        #expect(gestures > 3)
    }

    @Test("the same seed gives the same scenes")
    func seeded() {
        func scenes(_ seed: UInt32) -> [BustDirector.Scene] {
            var director = BustDirector(
                poses: 4, gestures: [(pose: 0, duration: 3), (pose: 0, duration: 2)], seed: seed)
            var all: [BustDirector.Scene] = []
            for round in 0..<20 {
                all += hold(&director, seconds: 2, voiced: true).map(\.scene)
                all += hold(&director, seconds: round % 4 == 3 ? 40 : 0.5, voiced: false).map(\.scene)
            }
            return all
        }
        #expect(scenes(5) == scenes(5))
        #expect(scenes(5) != scenes(6))
    }
}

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

    @Test("a phrase's end takes another pose, once the pose has held long enough")
    func phraseEnd() throws {
        var director = BustDirector(poses: 3, gestures: [], seed: 7)
        let speaking = hold(&director, seconds: 5, voiced: true)
        #expect(speaking.allSatisfy { $0.scene.pose == 0 })
        let pause = hold(&director, seconds: 0.5, voiced: false, from: 5)
        let change = try #require(pause.first { $0.scene.pose != 0 })
        #expect(abs(change.time - (5 + BustDirector.phraseEnd)) < 2 * frameTime)
    }

    @Test("a pause inside a phrase, or a pose held too briefly, keeps the pose")
    func keeps() {
        var director = BustDirector(poses: 3, gestures: [], seed: 7)
        var scenes = hold(&director, seconds: 2, voiced: true)
        scenes += hold(&director, seconds: 0.2, voiced: false)
        scenes += hold(&director, seconds: 1, voiced: true)
        // The phrase ends 3.2 s in: the pose has not held 4 s.
        scenes += hold(&director, seconds: 0.5, voiced: false)
        scenes += hold(&director, seconds: 0.5, voiced: true)
        #expect(scenes.allSatisfy { $0.scene.pose == 0 && $0.scene.gesture == nil })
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
    }

    @Test("in silence, a pose without gestures gives way to one that has some, which then makes its own")
    func givesWay() throws {
        var director = BustDirector(poses: 3, gestures: [(pose: 2, duration: 3)], seed: 7)
        let quiet = hold(&director, seconds: 15, voiced: false)
        let change = try #require(quiet.first { $0.scene.pose != 0 })
        #expect(change.scene.pose == 2)
        #expect(change.time >= BustDirector.shortestPose)
        let gesture = try #require(quiet.first { $0.scene.gesture != nil })
        #expect(gesture.scene.pose == 2)
        #expect(gesture.time - change.time >= BustDirector.settle - frameTime)
    }

    @Test("a pose always holds long enough, and nothing changes under a gesture")
    func invariants() {
        var director = BustDirector(
            poses: 5, gestures: [(pose: 0, duration: 4), (pose: 0, duration: 4), (pose: 1, duration: 4)], seed: 3)
        var scenes: [(time: Double, scene: BustDirector.Scene)] = []
        // Phrases of 1 to 3 s, pauses of 0.2 to 1.2 s, and now and then a long silence.
        var time = 0.0
        for round in 0..<60 {
            let phrase = 1 + Double(round % 3)
            let pause = round % 7 == 6 ? 12 : 0.2 + Double(round % 5) * 0.25
            scenes += hold(&director, seconds: phrase, voiced: true, from: time)
            scenes += hold(&director, seconds: pause, voiced: false, from: time + phrase)
            time += phrase + pause
        }
        var poseSince = 0.0
        var gestures = 0
        for (previous, next) in zip(scenes, scenes.dropFirst()) {
            if next.scene.pose != previous.scene.pose {
                #expect(next.time - poseSince >= BustDirector.shortestPose - frameTime)
                #expect(previous.scene.gesture == nil, "never under a gesture")
                poseSince = next.time
            }
            if next.scene.gesture != nil, previous.scene.gesture == nil {
                gestures += 1
                #expect(next.time - poseSince >= BustDirector.settle - frameTime)
            }
        }
        #expect(gestures > 3)
        #expect(Set(scenes.map(\.scene.pose)).count >= 4, "it goes through its poses")
    }

    @Test("the same seed gives the same scenes")
    func seeded() {
        func scenes(_ seed: UInt32) -> [BustDirector.Scene] {
            var director = BustDirector(poses: 4, gestures: [(pose: 1, duration: 3)], seed: seed)
            var all: [BustDirector.Scene] = []
            for round in 0..<20 {
                all += hold(&director, seconds: 2, voiced: true).map(\.scene)
                all += hold(&director, seconds: round % 4 == 3 ? 9 : 0.5, voiced: false).map(\.scene)
            }
            return all
        }
        #expect(scenes(5) == scenes(5))
        #expect(scenes(5) != scenes(6))
    }
}

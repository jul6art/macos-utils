import Testing

@testable import FaceAnimation

@Suite("The person's smile and wave, answered")
struct ViewerSignsTests {
    private let frameTime = 1.0 / 60

    @Test("a smile is the mouth widened and its corners lifted, against the person's own rest")
    func smile() {
        var reader = SmileReader()
        var seen: [Bool] = []
        for _ in 0..<20 { seen.append(reader.read(width: 0.40, lift: 0.0)) }
        #expect(!seen.contains(true))
        // Wider alone (a head come closer, a word): no smile.
        let wider = reader.read(width: 0.44, lift: 0.0)
        let smiling = reader.read(width: 0.45, lift: 0.012)
        // It lasts while the mouth stays wide, even as the corners settle.
        let lasting = reader.read(width: 0.43, lift: 0.004)
        let over = reader.read(width: 0.40, lift: 0.0)
        #expect(!wider && smiling && lasting && !over)
    }

    @Test("a raised open hand, seen three readings out of six, is one wave; the next counts four seconds later")
    func wave() {
        var reader = WaveReader()
        let first = [
            reader.read(raised: true, time: 0), reader.read(raised: false, time: 0.1),
            reader.read(raised: false, time: 0.2), reader.read(raised: true, time: 0.3),
            reader.read(raised: false, time: 0.4), reader.read(raised: true, time: 0.5),
        ]
        #expect(first == [false, false, false, false, false, true])
        var again: [Bool] = []
        for step in 4..<46 { again.append(reader.read(raised: true, time: Double(step) / 10)) }
        // 4.5 s: four seconds after the first, and three raised readings since.
        #expect(again.firstIndex(of: true) == 41 && again.filter { $0 }.count == 1)
    }

    @Test("the face smiles back after a beat, as long as the person does; a wave raises its brows")
    func answer() {
        let animator = FaceAnimator(seed: 1)
        var pose = FacePose()
        for _ in 0..<60 { pose = animator.update(dt: frameTime, voice: nil, moment: .waiting) }
        let resting = pose[.mouthSmileLeft]
        animator.viewerSmiles = true
        for _ in 0..<12 { pose = animator.update(dt: frameTime, voice: nil, moment: .waiting) }
        #expect(pose[.mouthSmileLeft] < resting + 0.05)
        for _ in 0..<90 { pose = animator.update(dt: frameTime, voice: nil, moment: .waiting) }
        #expect(pose[.mouthSmileLeft] > 0.7 && pose[.mouthSmileRight] > 0.7)
        animator.viewerSmiles = false
        for _ in 0..<180 { pose = animator.update(dt: frameTime, voice: nil, moment: .waiting) }
        #expect(pose[.mouthSmileLeft] < resting + 0.05)

        let brows = pose[.browInnerUp]
        animator.greet()
        for _ in 0..<50 { pose = animator.update(dt: frameTime, voice: nil, moment: .waiting) }
        #expect(pose[.browInnerUp] > brows + 0.2 && pose[.mouthSmileLeft] > 0.6)
        // The wave's smile outlasts the brows: still broad at two and a half seconds, gone by four and a half.
        for _ in 0..<100 { pose = animator.update(dt: frameTime, voice: nil, moment: .waiting) }
        #expect(pose[.mouthSmileLeft] > 0.7)
        for _ in 0..<120 { pose = animator.update(dt: frameTime, voice: nil, moment: .waiting) }
        #expect(pose[.mouthSmileLeft] < resting + 0.1)
    }
}

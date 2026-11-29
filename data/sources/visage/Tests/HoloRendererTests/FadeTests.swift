import Testing

@testable import HoloRenderer

@Suite("Changing faces")
struct FadeTests {
    @Test("the new face rises as the old one fades, in fadeDuration, never both dark nor both whole")
    func fade() {
        let start = HoloRenderer.fade(elapsed: 0)
        #expect(start.incoming == 0 && start.outgoing == 1)
        let end = HoloRenderer.fade(elapsed: HoloRenderer.fadeDuration)
        #expect(end.incoming == 1 && end.outgoing == 0)
        var last: Float = -1
        for step in 0...60 {
            let weights = HoloRenderer.fade(elapsed: HoloRenderer.fadeDuration * Double(step) / 60)
            #expect(weights.incoming >= last)
            #expect(abs(weights.incoming + weights.outgoing - 1) < 1e-6)
            last = weights.incoming
        }
    }

    @Test("a bust's poses fade one into the next without the person turning half transparent")
    func bustFade() {
        let start = HoloRenderer.fade(elapsed: 0, bust: true)
        #expect(start.incoming == 0 && start.outgoing == 1)
        let end = HoloRenderer.fade(elapsed: HoloRenderer.fadeDuration, bust: true)
        #expect(end.incoming == 1 && end.outgoing == 0)
        for step in 0...60 {
            let weights = HoloRenderer.fade(elapsed: HoloRenderer.fadeDuration * Double(step) / 60, bust: true)
            // The pose coming in, over the pose going: how much of the person covers where both stand.
            let cover = weights.incoming + weights.outgoing * (1 - weights.incoming)
            #expect(cover > 0.84)
        }
        let face = HoloRenderer.fade(elapsed: HoloRenderer.fadeDuration / 2)
        #expect(face.incoming + face.outgoing * (1 - face.incoming) < 0.8, "a face changing still fades through")
    }
}

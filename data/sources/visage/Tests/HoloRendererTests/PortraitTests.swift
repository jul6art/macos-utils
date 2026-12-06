import Foundation
import Metal
import Testing
import simd

@testable import FaceAnimation
@testable import HoloRenderer

@Suite("The portraits")
struct PortraitTests {
    private static let faces = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appending(path: "../../Resources/Faces").standardized

    private struct Entry: Decodable { let id: String }

    private static var ids: [String] {
        guard let data = try? Data(contentsOf: faces.appending(path: "faces.json")) else { return [] }
        return (try? JSONDecoder().decode([Entry].self, from: data).map(\.id)) ?? []
    }

    /// A small library: four key mouths (the rest, open, open and round, pressed), the lids, a smile, the brows
    /// raised, a 3 × 3 grid of poses.
    private let index = PortraitHead.Index(
        size: [100, 80], patch: [0, 0, 100, 80],
        keys: [[0, 0, 0, 0, 0, 0], [-1, 0, 0, 0, 0, 0], [-1, 1, 0, 0, 0, 0], [1, 0, 0, 0, 0, 0]], yaw: [-10, 0, 10],
        pitch: [-5, 0, 5],
        flowSize: [8, 6], eyes: [0.2, 0.3, 0.8, 0.5], head: [0.25, 0.05, 0.75, 0.8],
        expressions: ["k00", "k01", "k02", "k03", "half", "blink", "smile", "brow"], expressionFlowSize: [8, 6],
        expressionFlowBox: [0.2, 0.2, 0.8, 0.9], mouthBox: [0.35, 0.6, 0.65, 0.8],
        jaw: [0, 0.04, 0.03, 0, 0, 0, 0.002, 0], insideJaw: 0.04, surfaceSize: [25, 20])

    private func pose(_ shapes: [(FaceShape, Float)] = [], head: SIMD3<Float> = .zero) -> FacePose {
        var pose = FacePose()
        for (shape, weight) in shapes { pose[shape] = weight }
        pose.head = head
        return pose
    }

    private func weight(of name: String, in picks: [PortraitHead.Pick]) -> Float {
        picks.filter { index.expressions[$0.index] == name }.map(\.weight).reduce(0, +)
    }

    @Test("the shipped portraits load, light, each with its expressions, its matte, its flows and its hologram's lines")
    func shipped() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        #expect(Self.ids.count >= 2)
        for id in Self.ids {
            let directory = Self.faces.appending(path: id)
            let head = try PortraitHead(directory: directory, device: device)
            let index = head.index
            #expect(index.expressions.count == index.keys.count + 4 && index.expressions.last == "brow", "\(id)")
            #expect(index.keys.allSatisfy { $0.count == 6 } && index.keys[0].allSatisfy { $0 == 0 }, "\(id)")
            #expect(head.expressions.count == index.expressions.count)
            #expect(head.flows.arrayLength == index.yaw.count * index.pitch.count)
            #expect(index.yaw.contains(0) && index.pitch.contains(0))
            #expect(head.moves.arrayLength == index.expressions.count, "\(id)")
            #expect(head.features.width == index.size[0] / 2 && head.features.height == index.size[1] / 2, "\(id)")
            #expect(head.relief.width == head.features.width && head.relief.height == head.features.height, "\(id)")
            #expect(head.moves.width == index.expressionFlowSize[0] && index.expressionFlowBox.count == 4, "\(id)")
            // The mouth's inside: one layer of cavity.png per expression, over the mouth's box, as its upper and
            // lower teeth; a jaw for each expression, the widest open's the inside's.
            #expect(head.cavity.height == head.upper.height * index.expressions.count, "\(id)")
            #expect(head.upper.width == head.cavity.width && head.lower.width == head.upper.width, "\(id)")
            #expect(index.jaw.count == index.expressions.count && index.jaw.contains(index.insideJaw), "\(id)")
            // The points' surface, a quarter of the portrait; the skin, half.
            #expect(head.surface.width == index.size[0] / 4 && head.surface.height == index.size[1] / 4, "\(id)")
            #expect(head.skin.width == head.relief.width && head.skin.height == head.relief.height, "\(id)")
            #expect(
                index.expressions[Int(head.otherLayers.x)] == "half"
                    && index.expressions[Int(head.otherLayers.y)] == "blink"
                    && index.expressions[Int(head.otherLayers.z)] == "smile")
            let files = try FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: [.fileSizeKey])
            let bytes = try files.reduce(0) { $0 + (try $1.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) }
            #expect(bytes < 8_000_000, "\(id): \(bytes) bytes")
        }
    }

    @Test("the lips pick the key mouths nearest them: the rest at rest, one key on it, two halfway")
    func mouth() {
        let rest = PortraitHead.frame(index, pose: pose(), viewer: .zero)
        #expect(weight(of: "k00", in: rest.mouth) > 0.99)
        let open = PortraitHead.frame(index, pose: pose(), viewer: .zero, mouth: SIMD8(-1, 0, 0, 0, 0, 0, 0, 0))
        #expect(weight(of: "k01", in: open.mouth) > 0.99)
        let halfway = PortraitHead.frame(
            index, pose: pose(), viewer: .zero, mouth: SIMD8(-0.5, 0, 0, 0, 0, 0, 0, 0))
        #expect(abs(weight(of: "k00", in: halfway.mouth) - 0.5) < 0.01)
        #expect(abs(weight(of: "k01", in: halfway.mouth) - 0.5) < 0.01)
        // The jaw, for the inside's lower teeth: as the key mouths mix.
        #expect(rest.jaw < 1e-4 && abs(open.jaw - 0.04) < 1e-3 && abs(halfway.jaw - 0.02) < 1e-3)
    }

    @Test("the jaw and the funnel make the lips of the vowels: shut at rest, an a, a round o, an ou pushed out")
    func vowels() {
        let rest = pose([(.jawOpen, 0.06)])
        #expect(PortraitHead.mouth(rest) == .zero)
        #expect(weight(of: "k00", in: PortraitHead.frame(index, pose: rest, viewer: .zero).mouth) > 0.99)
        let vowels = PortraitHead.vowels
        let a = PortraitHead.mouth(pose([(.jawOpen, 0.69)]))
        #expect(simd_distance(a, vowels.a + 0.3 * vowels.i) < 1e-4)
        let o = PortraitHead.mouth(pose([(.jawOpen, 0.69), (.mouthFunnel, 0.6)]))
        #expect(simd_distance(o, vowels.o) < 1e-4)
        let ou = PortraitHead.mouth(pose([(.jawOpen, 0.09), (.mouthFunnel, 0.6)]))
        #expect(simd_distance(ou, 1.3 * 0.6 * vowels.ou + 0.4 * vowels.o) < 1e-4)
        // An "s", the jaw barely open and the lips spread: the "i" whole.
        let s = PortraitHead.mouth(pose([(.jawOpen, 0.1), (.mouthStretchLeft, 0.45), (.mouthStretchRight, 0.45)]))
        #expect(simd_distance(s, (0.1 - 0.09) / 0.6 * vowels.a + vowels.i) < 1e-4)
        // In the key mouths' modes, the first opens the mouth (negative), the second spreads it: an "a" opens wide
        // and spreads, an "o" as wide and rounds, an "ou" barely opens.
        #expect(a[0] < -2.5 && o[0] < -2.5 && ou[0] > -2)
        #expect(a[1] > 0.5 && o[1] < -0.5 && ou[1] < -0.5)
    }

    @Test("every frame's weights add up to one and stay in the library, whatever the pose")
    func weights() {
        for step in 0..<40 {
            let t = Float(step) / 39
            let frame = PortraitHead.frame(
                index, pose: pose(head: SIMD3(t - 0.5, 0.6 - t, 0)), viewer: SIMD2(2 * t - 1, 1 - 2 * t),
                mouth: SIMD8(2 * t - 1, 1 - t, t, 0, 0, 0, 0, 0))
            #expect(abs(frame.mouth.map(\.weight).reduce(0, +) - 1) < 1e-5)
            #expect(abs(frame.poses.map(\.weight).reduce(0, +) - 1) < 1e-5)
            #expect(frame.mouth.allSatisfy { index.expressions.indices.contains($0.index) })
            #expect(frame.poses.allSatisfy { (0..<9).contains($0.index) })
        }
    }

    @Test("the face turns towards the viewer as the 3D head did: the model counts the other way")
    func towardsTheViewer() {
        let right = PortraitHead.angles(head: .zero, viewer: SIMD2(1, 0))
        #expect(right.yaw < -12 && right.yaw > -13.5 && right.pitch == 0)
        let above = PortraitHead.angles(head: .zero, viewer: SIMD2(0, 1))
        #expect(above.pitch < -6.5 && above.pitch > -7.5 && above.yaw == 0)
        // At rest, facing the viewer: the frontal pose alone.
        let frame = PortraitHead.frame(index, pose: pose(), viewer: .zero)
        #expect(frame.poses.first { $0.weight == 1 }?.index == 1 * 3 + 1)
    }

    @Test("the mouth follows as a jaw with its weight: smoothly, never beyond, there in a few tenths")
    func damp() {
        var state = (value: SIMD8<Float>.zero, velocity: SIMD8<Float>.zero)
        let target = SIMD8<Float>(1, 0.5, 0, 0, 0, 0, 0, 0)
        state = PortraitHead.damp(state.value, velocity: state.velocity, towards: target, dt: 1 / 60)
        // A first frame's way from rest: less than a plain easing over the same time would go.
        let easing = 1 - exp(-(1 / 60) / PortraitHead.mouthSmoothing)
        #expect(state.value[0] > 0 && state.value[0] < easing - 0.05)
        var highest: Float = 0
        for _ in 0..<30 {
            state = PortraitHead.damp(state.value, velocity: state.velocity, towards: target, dt: 1 / 60)
            highest = max(highest, state.value[0])
        }
        #expect(highest <= 1 && state.value[0] > 0.99 && abs(state.value[1] - 0.5) < 0.01)
        let start = SIMD8<Float>(0.3, 0.2, 0, 0, 0, 0, 0, 0)
        let still = PortraitHead.damp(start, velocity: .zero, towards: target, dt: 0)
        #expect(simd_distance(still.value, start) < 1e-6)
    }

    @Test("a p shuts the lips over a mouth still open, whatever its damping")
    func lips() {
        let open = SIMD8<Float>(-1, 0, 0, 0, 0, 0, 0, 0)
        let shut = PortraitHead.frame(index, pose: pose([(.mouthClose, 1)]), viewer: .zero, mouth: open)
        #expect(weight(of: "k00", in: shut.mouth) > 0.99)
        #expect(shut.jaw < 1e-4)
        let parting = PortraitHead.lips(open, pose: pose([(.mouthClose, 0.5)]))
        #expect(parting == SIMD8(-0.5, 0, 0, 0, 0, 0, 0, 0))
    }

    @Test("the smile: none at the resting smile, whole as the face answers one, less as the mouth opens")
    func smile() {
        #expect(PortraitHead.smile(pose([(.mouthSmileLeft, 0.4), (.mouthSmileRight, 0.4)])) == 0)
        let answering = pose([(.mouthSmileLeft, 0.85), (.mouthSmileRight, 0.85)])
        #expect(PortraitHead.frame(index, pose: answering, viewer: .zero).smile > 0.999)
        let speaking = PortraitHead.frame(
            index, pose: answering, viewer: .zero, mouth: SIMD8(-1, 0, 0, 0, 0, 0, 0, 0))
        #expect(speaking.smile < 0.01)
    }

    @Test("the brows: still at rest, raised as the voice rises, never on a portrait without them")
    func brows() {
        #expect(PortraitHead.frame(index, pose: pose(), viewer: .zero).brow == 0)
        let halfway = PortraitHead.frame(index, pose: pose([(.browInnerUp, 0.25)]), viewer: .zero)
        #expect(abs(halfway.brow - 0.5) < 1e-5)
        #expect(PortraitHead.frame(index, pose: pose([(.browInnerUp, 0.6)]), viewer: .zero).brow == 1)
        let without = PortraitHead.Index(
            size: index.size, patch: index.patch, keys: index.keys, yaw: index.yaw, pitch: index.pitch,
            flowSize: index.flowSize, eyes: index.eyes, head: index.head,
            expressions: Array(index.expressions.dropLast()), expressionFlowSize: index.expressionFlowSize,
            expressionFlowBox: index.expressionFlowBox,
            mouthBox: index.mouthBox, jaw: Array(index.jaw.dropLast()), insideJaw: index.insideJaw,
            surfaceSize: index.surfaceSize)
        #expect(PortraitHead.frame(without, pose: pose([(.browInnerUp, 0.6)]), viewer: .zero).brow == 0)
    }

    @Test("the lids: open at rest, half shut halfway, shut in a blink")
    func lids() {
        #expect(PortraitHead.lid(pose([(.eyeBlinkLeft, FaceAnimator.restingLid)])) == 0)
        #expect(PortraitHead.lid(pose([(.eyeBlinkLeft, 1), (.eyeBlinkRight, 1)])) == 1)
        #expect(abs(PortraitHead.lid(pose([(.eyeBlinkRight, 0.55)])) - 0.5) < 1e-5)
    }

    @Test("a face leaning sideways says its tilt; one upright, as every shipped portrait, says none")
    func tilt() throws {
        let fields = """
            "size": [100, 80], "patch": [0, 0, 100, 80], "keys": [[0, 0, 0, 0, 0, 0]], "yaw": [0], "pitch": [0],
            "flowSize": [8, 6], "eyes": [0.2, 0.3, 0.8, 0.5], "head": [0.25, 0.05, 0.75, 0.8],
            "expressions": ["k00"], "expressionFlowSize": [8, 6], "expressionFlowBox": [0.2, 0.2, 0.8, 0.9],
            "mouthBox": [0.35, 0.6, 0.65, 0.8], "jaw": [0], "insideJaw": 0.04, "surfaceSize": [25, 20]
            """
        let decode = { (json: String) in try JSONDecoder().decode(PortraitHead.Index.self, from: Data(json.utf8)) }
        #expect(try decode("{\(fields)}").tilt == nil)
        #expect(try decode("{\(fields), \"tilt\": -0.745}").tilt == -0.745)
        for id in Self.ids {
            let data = try Data(contentsOf: Self.faces.appending(path: "\(id)/portrait.json"))
            #expect((try JSONDecoder().decode(PortraitHead.Index.self, from: data).tilt ?? 0) == 0, "\(id)")
        }
    }

    @Test("a value beyond the grid takes its end")
    func bracket() {
        #expect(PortraitHead.bracket([0, 1, 2], -3) == (0, 1, 0))
        #expect(PortraitHead.bracket([0, 1, 2], 5) == (1, 2, 1))
        #expect(PortraitHead.bracket([0, 1, 2], 1.5) == (1, 2, 0.5))
    }

    @Test("the head, hair included, fits the window: at most 62 % high and 80 % wide, centred, its top at 12 %")
    func fit() {
        let head = SIMD4<Float>(0.22, 0.0, 0.83, 0.91)
        for viewport in [SIMD2<Float>(420, 520), SIMD2(200, 520), SIMD2(1200, 700)] {
            let fit = HoloRenderer.portraitFit(viewport: viewport, portrait: SIMD2(1212, 1008), head: head)
            // Where the head's corners land in the window: (uv - offset) / scale.
            let scale = SIMD2(fit.x, fit.y)
            let offset = SIMD2(fit.z, fit.w)
            let topLeft = (SIMD2(head.x, head.y) - offset) / scale
            let bottomRight = (SIMD2(head.z, head.w) - offset) / scale
            #expect(bottomRight.y - topLeft.y <= 0.62 + 1e-4)
            #expect(bottomRight.x - topLeft.x <= 0.8 + 1e-4)
            #expect(abs((topLeft.x + bottomRight.x) / 2 - 0.5) < 1e-4)
            #expect(abs(topLeft.y - 0.12) < 1e-4)
            #expect(topLeft.x >= 0 && bottomRight.x <= 1, "the hair stays in the window")
        }
    }

    @Test("a bust's frame fits the window whole, as large as it can, centred both ways")
    func bustFit() {
        let frame = SIMD4<Float>(0, 0, 1, 1)
        for viewport in [SIMD2<Float>(624, 520), SIMD2(420, 520), SIMD2(1600, 600)] {
            let fit = HoloRenderer.portraitFit(
                viewport: viewport, portrait: SIMD2(1152, 960), head: SIMD4(0.3, 0, 0.7, 0.5), frame: frame)
            let scale = SIMD2(fit.x, fit.y)
            let offset = SIMD2(fit.z, fit.w)
            let topLeft = (SIMD2(frame.x, frame.y) - offset) / scale
            let bottomRight = (SIMD2(frame.z, frame.w) - offset) / scale
            #expect(topLeft.x >= -1e-4 && topLeft.y >= -1e-4 && bottomRight.x <= 1 + 1e-4 && bottomRight.y <= 1 + 1e-4)
            #expect(abs(topLeft.x) < 1e-4 || abs(topLeft.y) < 1e-4, "as large as the window allows")
            #expect(abs((topLeft + bottomRight).x / 2 - 0.5) < 1e-4 && abs((topLeft + bottomRight).y / 2 - 0.5) < 1e-4)
        }
        // The bust's own window, as wide as its pictures: they fill it.
        let fit = HoloRenderer.portraitFit(
            viewport: SIMD2(624, 520), portrait: SIMD2(1152, 960), head: SIMD4(0.3, 0, 0.7, 0.5), frame: frame)
        #expect(abs(fit.x - 1) < 1e-4 && abs(fit.y - 1) < 1e-4 && abs(fit.z) < 1e-4 && abs(fit.w) < 1e-4)
    }
}

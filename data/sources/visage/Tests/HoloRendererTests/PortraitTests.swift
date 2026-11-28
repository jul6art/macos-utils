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

    /// A small library: two openings, two roundnesses, a 3 × 3 grid of poses.
    private let index = PortraitHead.Index(
        size: [100, 80], patch: [0, 0, 100, 80], open: [0, 1], round: [0, 1], yaw: [-10, 0, 10], pitch: [-5, 0, 5],
        flowSize: [8, 6], eyes: [0.2, 0.3, 0.8, 0.5], head: [0.25, 0.05, 0.75, 0.8],
        expressions: ["o0r0", "o0r1", "o1r0", "o1r1", "half", "blink", "smile"], expressionFlowSize: [8, 6],
        expressionFlowBox: [0.2, 0.2, 0.8, 0.9], mouthBox: [0.35, 0.6, 0.65, 0.8],
        jaw: [0, 0.01, 0.04, 0.03, 0, 0, 0.002], insideJaw: 0.04, surfaceSize: [25, 20],
        ringsBox: [0.25, 0.3, 0.75, 0.9], ringsSize: [12, 12])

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
            #expect(index.expressions.count == index.open.count * index.round.count + 3, "\(id)")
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
            // The loops around the eyes and the mouth: a quarter of the portrait, over their box, within it.
            let box = index.ringsBox
            #expect(box.count == 4 && box[0] >= 0 && box[1] >= 0 && box[2] <= 1 && box[3] <= 1, "\(id)")
            #expect(
                head.rings.arrayLength == 2
                    && abs(Float(head.rings.width * 4) - (box[2] - box[0]) * Float(index.size[0])) < 1
                    && abs(Float(head.rings.height * 4) - (box[3] - box[1]) * Float(index.size[1])) < 1, "\(id)")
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

    @Test("a mouth at rest shows the closed expression; speaking opens it, a round vowel rounds it")
    func mouth() {
        let rest = PortraitHead.frame(index, pose: pose([(.jawOpen, 0.06)]), viewer: .zero)
        #expect(weight(of: "o0r0", in: rest.mouth) == 1)
        let wide = PortraitHead.frame(index, pose: pose([(.jawOpen, 0.69)]), viewer: .zero)
        #expect(weight(of: "o1r0", in: wide.mouth) == 1)
        let round = PortraitHead.frame(index, pose: pose([(.jawOpen, 0.69), (.mouthFunnel, 0.6)]), viewer: .zero)
        #expect(weight(of: "o1r1", in: round.mouth) == 1)
        let halfway = PortraitHead.frame(index, pose: pose([(.jawOpen, 0.39)]), viewer: .zero)
        #expect(abs(weight(of: "o0r0", in: halfway.mouth) - 0.5) < 1e-4)
        #expect(abs(weight(of: "o1r0", in: halfway.mouth) - 0.5) < 1e-4)
        // The jaw, for the inside's lower teeth: as the expressions mix.
        #expect(rest.jaw == 0 && abs(wide.jaw - 0.04) < 1e-6 && abs(halfway.jaw - 0.02) < 1e-6)
        #expect(abs(round.jaw - 0.03) < 1e-6)
    }

    @Test("every frame's weights add up to one and stay in the library, whatever the pose")
    func weights() {
        for step in 0..<40 {
            let t = Float(step) / 39
            let frame = PortraitHead.frame(
                index, pose: pose([(.jawOpen, t), (.mouthFunnel, 1 - t)], head: SIMD3(t - 0.5, 0.6 - t, 0)),
                viewer: SIMD2(2 * t - 1, 1 - 2 * t))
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
        var state = (value: SIMD2<Float>.zero, velocity: SIMD2<Float>.zero)
        let target = SIMD2<Float>(1, 0.5)
        state = PortraitHead.damp(state.value, velocity: state.velocity, towards: target, dt: 1 / 60)
        // A first frame's way from rest: less than a plain easing over the same time would go.
        let easing = 1 - exp(-(1 / 60) / PortraitHead.mouthSmoothing)
        #expect(state.value.x > 0 && state.value.x < easing - 0.05)
        var highest: Float = 0
        for _ in 0..<30 {
            state = PortraitHead.damp(state.value, velocity: state.velocity, towards: target, dt: 1 / 60)
            highest = max(highest, state.value.x)
        }
        #expect(highest <= 1 && state.value.x > 0.99 && abs(state.value.y - 0.5) < 0.01)
        let still = PortraitHead.damp(SIMD2(0.3, 0.2), velocity: .zero, towards: target, dt: 0)
        #expect(simd_distance(still.value, SIMD2(0.3, 0.2)) < 1e-6)
    }

    @Test("a p shuts the lips over a jaw still open, whatever its damping")
    func lips() {
        let shut = PortraitHead.frame(
            index, pose: pose([(.jawOpen, 0.5), (.mouthClose, 1)]), viewer: .zero, mouth: SIMD2(0.7, 0))
        #expect(weight(of: "o0r0", in: shut.mouth) == 1)
        #expect(shut.jaw == 0)
        let parting = PortraitHead.lips(SIMD2(0.6, 0.5), pose: pose([(.mouthClose, 0.5)]))
        #expect(abs(parting.x - 0.3) < 1e-6 && parting.y == 0.5)
    }

    @Test("the smile: none at the resting smile, whole as the face answers one, less as the mouth opens")
    func smile() {
        #expect(PortraitHead.smile(pose([(.mouthSmileLeft, 0.4), (.mouthSmileRight, 0.4)])) == 0)
        let answering = pose([(.mouthSmileLeft, 0.85), (.mouthSmileRight, 0.85)])
        #expect(PortraitHead.frame(index, pose: answering, viewer: .zero).smile == 1)
        let speaking = pose([(.mouthSmileLeft, 0.85), (.mouthSmileRight, 0.85), (.jawOpen, 0.24)])
        let open = PortraitHead.frame(index, pose: speaking, viewer: .zero).smile
        #expect(open > 0.4 && open < 0.6)
    }

    @Test("the lids: open at rest, half shut halfway, shut in a blink")
    func lids() {
        #expect(PortraitHead.lid(pose([(.eyeBlinkLeft, FaceAnimator.restingLid)])) == 0)
        #expect(PortraitHead.lid(pose([(.eyeBlinkLeft, 1), (.eyeBlinkRight, 1)])) == 1)
        #expect(abs(PortraitHead.lid(pose([(.eyeBlinkRight, 0.55)])) - 0.5) < 1e-5)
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
}

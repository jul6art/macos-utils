import Foundation
import Metal
import Testing

@testable import HoloRenderer

@Suite("A bust's gestures")
struct GestureTests {
    @Test("a gesture goes there and back: the movie's frame, and the frame one way it shows")
    func thereAndBack() {
        let frames = 49
        let fps = 24.0
        #expect(Gesture.frame(at: 0, frames: frames, fps: fps) == (0, 0))
        #expect(Gesture.frame(at: 48 / fps, frames: frames, fps: fps) == (48, 48))
        #expect(Gesture.frame(at: 60 / fps, frames: frames, fps: fps) == (60, 36))
        #expect(Gesture.frame(at: 96 / fps, frames: frames, fps: fps) == (96, 0))
        // Beyond either end, the still's own frame.
        #expect(Gesture.frame(at: 10, frames: frames, fps: fps) == (96, 0))
        #expect(Gesture.frame(at: -1, frames: frames, fps: fps) == (0, 0))
        #expect(abs(Gesture.duration(frames: frames, fps: fps) - 97 / fps) < 1e-9)
    }

    @Test("a gesture rises over the still and fades back into it, whole in between")
    func weight() {
        let duration = 97 / 24.0
        #expect(Gesture.weight(at: 0, duration: duration) == 0)
        #expect(Gesture.weight(at: duration, duration: duration) == 0)
        #expect(Gesture.weight(at: duration / 2, duration: duration) == 1)
        var last: Float = -1
        for step in 0...30 {
            let weight = Gesture.weight(at: Gesture.blend * Double(step) / 30, duration: duration)
            #expect(weight >= last)
            last = weight
        }
        #expect(last == 1)
    }

    @Test("a bust lists its poses, and its gestures when it has some")
    func bustIndex() throws {
        let decode = { (json: String) in try JSONDecoder().decode(Bust.Index.self, from: Data(json.utf8)) }
        #expect(try decode(#"{"poses": ["cheek", "wave"]}"#) == Bust.Index(poses: ["cheek", "wave"], gestures: []))
        #expect(try decode(#"{"poses": ["cheek"], "gestures": ["lift"]}"#).gestures == ["lift"])
    }

    @Test("a gesture reads its index and one flow per frame; a face missing for a frame is refused")
    func load() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let directory = FileManager.default.temporaryDirectory.appending(path: "gesture-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let face = "[1, 0, 0, 0, 1, 0]"
        func write(faces: [String]) throws {
            let json = """
                {"pose": "wave", "fps": 24, "frames": 2, "size": [768, 640], "flowSize": [4, 3],
                 "oval": [0.5, 0.3, 0.1, 0.15, 0.2], "faces": [\(faces.joined(separator: ", "))]}
                """
            try Data(json.utf8).write(to: directory.appending(path: "hello.json"))
        }
        // Two layers of 4 × 3 offsets, two half floats each.
        try Data(count: 2 * 4 * 3 * 2 * 2).write(to: directory.appending(path: "hello.bin"))
        try write(faces: [face, face])
        let gesture = try Gesture(directory: directory, name: "hello", device: device)
        #expect(gesture.index.pose == "wave" && gesture.index.frames == 2)
        #expect(gesture.flows.arrayLength == 2 && gesture.flows.width == 4 && gesture.flows.height == 3)
        #expect(gesture.movie.lastPathComponent == "hello.mp4")
        try write(faces: [face])
        #expect(throws: (any Error).self) { try Gesture(directory: directory, name: "hello", device: device) }
    }

    private static let nova = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appending(path: "../../Resources/Faces/nova/bust").standardized

    @Test("Nova's bust, as shipped: five poses framed whole, a gesture or two each, back on its still")
    func shipped() throws {
        let decoder = JSONDecoder()
        let index = try decoder.decode(Bust.Index.self, from: Data(contentsOf: Self.nova.appending(path: "bust.json")))
        #expect(index.poses.count == 5 && index.gestures.count == 6)
        for pose in index.poses {
            let portrait = try decoder.decode(
                PortraitHead.Index.self, from: Data(contentsOf: Self.nova.appending(path: "\(pose)/portrait.json")))
            #expect(portrait.frame == [0, 0, 1, 1], "\(pose)")
            #expect(portrait.expressions.count == 35, "\(pose)")
        }
        let gestures = Self.nova.appending(path: "gestures")
        for name in index.gestures {
            let gesture = try decoder.decode(
                Gesture.Index.self, from: Data(contentsOf: gestures.appending(path: "\(name).json")))
            #expect(index.poses.contains(gesture.pose), "\(name)")
            #expect(gesture.faces.count == gesture.frames, "\(name)")
            #expect(gesture.faces.first == [1, 0, 0, 0, 1, 0], "\(name): its first frame is the still")
            let flows = try FileManager.default.attributesOfItem(atPath: gestures.appending(path: "\(name).bin").path)
            #expect(flows[.size] as? Int == gesture.frames * gesture.flowSize[0] * gesture.flowSize[1] * 4, "\(name)")
        }
    }

    @Test("a gesture's movie decodes in order onto the GPU: its picture over its matte, there and back")
    func movie() async throws {
        guard let device = MTLCreateSystemDefaultDevice() else { return }
        let bust = try Bust(directory: Self.nova, device: device)
        #expect(bust.poses.count == 5 && bust.gestures.count == 6)
        #expect(Set(bust.gesturePoses).count == 5, "every pose has its gesture")
        #expect(bust.gesturePoses.allSatisfy { $0 < bust.poses.count })
        let gesture = try #require(bust.gestures.first)
        let player = try await GesturePlayer.open(gesture, device: device)
        let first = try #require(player.picture(0))
        #expect(first.width == gesture.index.size[0] && first.height == 2 * gesture.index.size[1])
        let last = 2 * gesture.index.frames - 2
        #expect(player.picture(last) != nil)
        // Past its end, the last picture decoded.
        #expect(player.picture(last + 5) != nil)
    }
}

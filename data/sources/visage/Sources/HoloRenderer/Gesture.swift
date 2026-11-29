import AVFoundation
import CoreVideo
import Foundation
import Metal

/// A bust (spec, § 8.4): the same person from the waist up, in a few poses framed alike, each a portrait of its
/// own; and gestures, each a clip that leaves its pose and comes back to it.
public final class Bust: @unchecked Sendable {
    /// bust.json.
    public struct Index: Decodable, Sendable, Equatable {
        /// The poses' directories, the first one at rest.
        public let poses: [String]
        /// The gestures' names, their files in `gestures/`.
        public let gestures: [String]

        public init(poses: [String], gestures: [String]) {
            self.poses = poses
            self.gestures = gestures
        }

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            poses = try container.decode([String].self, forKey: .poses)
            gestures = try container.decodeIfPresent([String].self, forKey: .gestures) ?? []
        }

        private enum CodingKeys: String, CodingKey {
            case poses, gestures
        }
    }

    public let index: Index
    public let poses: [PortraitHead]
    /// The gestures whose pose the bust has.
    public let gestures: [Gesture]
    /// The GPU its poses live on, where its gestures' movies are decoded.
    public let device: MTLDevice

    /// Reads the bust in `directory`: its poses, then its gestures. About a second: off the main thread.
    public init(directory: URL, device: MTLDevice) throws {
        self.device = device
        let json = try Data(contentsOf: directory.appending(path: "bust.json"))
        index = try JSONDecoder().decode(Index.self, from: json)
        poses = try index.poses.map {
            try PortraitHead(directory: directory.appending(path: $0, directoryHint: .isDirectory), device: device)
        }
        let known = index.poses
        gestures = try index.gestures.map {
            try Gesture(
                directory: directory.appending(path: "gestures", directoryHint: .isDirectory), name: $0,
                device: device)
        }.filter { known.contains($0.index.pose) }
    }

    /// Each gesture's pose, as its place among `poses`.
    public var gesturePoses: [Int] { gestures.map { index.poses.firstIndex(of: $0.index.pose) ?? 0 } }
}

/// A gesture (spec, § 8.4): a clip the video model made from its pose's still, there and back, each frame over its
/// matte; and for each frame, where the pose's face lies on it and where its body's points lie on the still.
public final class Gesture: @unchecked Sendable {
    /// <name>.json.
    public struct Index: Decodable, Sendable, Equatable {
        /// The pose it leaves and comes back to.
        public let pose: String
        public let fps: Double
        /// The frames one way: the movie holds them there and back, `2 × frames − 1`.
        public let frames: Int
        /// The clip's size, width then height; its movie is twice as high, the matte under the picture.
        public let size: [Int]
        /// The body's flows' size (<name>.bin), width then height.
        public let flowSize: [Int]
        /// The face's oval on the still: its centre (0 to 1 of the picture), its radii (in the picture's heights),
        /// its angle (radians, y down).
        public let oval: [Float]
        /// For each frame, the affine from its 0...1 to the still's, where the face lies: a, b, c, d, e, f, for
        /// x' = a x + b y + c, y' = d x + e y + f.
        public let faces: [[Float]]

        public init(
            pose: String, fps: Double, frames: Int, size: [Int], flowSize: [Int], oval: [Float], faces: [[Float]]
        ) {
            self.pose = pose
            self.fps = fps
            self.frames = frames
            self.size = size
            self.flowSize = flowSize
            self.oval = oval
            self.faces = faces
        }
    }

    public let name: String
    public let index: Index
    /// The movie: H.264, the picture over its matte.
    public let movie: URL
    /// One layer per frame, rg16Float: where each of its points lies on the still, as an offset in 0...1.
    let flows: MTLTexture

    public init(directory: URL, name: String, device: MTLDevice) throws {
        self.name = name
        let json = try Data(contentsOf: directory.appending(path: "\(name).json"))
        index = try JSONDecoder().decode(Index.self, from: json)
        guard index.faces.count == index.frames, index.faces.allSatisfy({ $0.count == 6 }), index.oval.count == 5
        else { throw PortraitHead.LoadError.unreadable("\(name).json") }
        movie = directory.appending(path: "\(name).mp4")
        flows = try PortraitHead.flows(
            directory.appending(path: "\(name).bin"), size: index.flowSize, layers: index.frames, device: device)
    }

    /// How long it lasts, there and back.
    public var duration: Double { Self.duration(frames: index.frames, fps: index.fps) }

    static func duration(frames: Int, fps: Double) -> Double { Double(2 * frames - 1) / fps }

    /// The movie's frame `seconds` in, and the frame one way it shows: there, then back.
    public static func frame(at seconds: Double, frames: Int, fps: Double) -> (movie: Int, oneWay: Int) {
        let last = 2 * frames - 2
        let movie = min(max(Int((seconds * fps).rounded(.down)), 0), last)
        return (movie, movie < frames ? movie : last - movie)
    }

    /// How long the gesture takes to rise over the still, and to fade back into it.
    public static let blend = 0.3

    /// How much of the gesture shows `seconds` in: it rises over the still's own picture, and fades back into it,
    /// so that the clip's first and last frames, the video model's, never jump from the still's.
    public static func weight(at seconds: Double, duration: Double) -> Float {
        func rise(_ t: Double) -> Double {
            let x = min(max(t / blend, 0), 1)
            return x * x * (3 - 2 * x)
        }
        return Float(rise(seconds) * rise(duration - seconds))
    }
}

/// What a gesture shows in a frame (spec, § 8.4): its movie's picture, the frame one way (where the face lies, the
/// body's way), and how much of it shows over the still.
public struct GestureFrame {
    public let gesture: Gesture
    public let picture: MTLTexture
    public let frame: Int
    public let weight: Float

    public init(gesture: Gesture, picture: MTLTexture, frame: Int, weight: Float) {
        self.gesture = gesture
        self.picture = picture
        self.frame = frame
        self.weight = weight
    }
}

/// Plays a gesture's movie, from its start: decodes its frames in order, onto the GPU, as they are asked for.
public final class GesturePlayer: @unchecked Sendable {
    public let gesture: Gesture
    private let reader: AVAssetReader
    private let output: AVAssetReaderTrackOutput
    private let cache: CVMetalTextureCache
    /// The movie's frame last decoded, and its picture.
    private var decoded = -1
    private var picture: MTLTexture?
    /// The last pictures handed out, which frames still in flight on the GPU may read.
    private var kept: [CVMetalTexture] = []

    /// Opens the gesture's movie, its header read without blocking a thread: live, off the main thread.
    public static func open(_ gesture: Gesture, device: MTLDevice) async throws -> GesturePlayer {
        let asset = AVURLAsset(url: gesture.movie)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw PortraitHead.LoadError.unreadable(gesture.movie.lastPathComponent)
        }
        return try GesturePlayer(gesture: gesture, asset: asset, track: track, device: device)
    }

    /// Opens it on a thread that may wait, filming a file: never from a task, as it waits for one to read the
    /// movie's header (several such waits at once could hold every thread of the tasks' pool).
    public convenience init(gesture: Gesture, device: MTLDevice) throws {
        let asset = AVURLAsset(url: gesture.movie)
        let box = TrackBox()
        let done = DispatchSemaphore(value: 0)
        Task.detached {
            box.track = try? await asset.loadTracks(withMediaType: .video).first
            done.signal()
        }
        done.wait()
        guard let track = box.track else { throw PortraitHead.LoadError.unreadable(gesture.movie.lastPathComponent) }
        try self.init(gesture: gesture, asset: asset, track: track, device: device)
    }

    private init(gesture: Gesture, asset: AVURLAsset, track: AVAssetTrack, device: MTLDevice) throws {
        self.gesture = gesture
        var textureCache: CVMetalTextureCache?
        CVMetalTextureCacheCreate(nil, nil, device, nil, &textureCache)
        guard let textureCache else { throw PortraitHead.LoadError.unreadable(gesture.movie.lastPathComponent) }
        reader = try AVAssetReader(asset: asset)
        output = AVAssetReaderTrackOutput(
            track: track,
            outputSettings: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferMetalCompatibilityKey as String: true,
            ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        cache = textureCache
        guard reader.startReading() else {
            throw reader.error ?? PortraitHead.LoadError.unreadable(gesture.movie.lastPathComponent)
        }
    }

    deinit {
        reader.cancelReading()
    }

    private final class TrackBox: @unchecked Sendable {
        var track: AVAssetTrack?
    }

    /// The movie's frame `n`: decodes on to it; one already passed gives the last decoded.
    public func picture(_ n: Int) -> MTLTexture? {
        while decoded < n, let sample = output.copyNextSampleBuffer() {
            decoded += 1
            guard decoded >= n, let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
            var texture: CVMetalTexture?
            CVMetalTextureCacheCreateTextureFromImage(
                nil, cache, buffer, nil, .bgra8Unorm, CVPixelBufferGetWidth(buffer), CVPixelBufferGetHeight(buffer), 0,
                &texture)
            guard let texture, let metal = CVMetalTextureGetTexture(texture) else { continue }
            picture = metal
            kept.append(texture)
            if kept.count > 4 { kept.removeFirst() }
        }
        return picture
    }
}

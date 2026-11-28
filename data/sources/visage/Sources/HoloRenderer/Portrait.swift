import FaceAnimation
import Foundation
import Metal
import MetalKit
import simd

/// A portrait (spec, § 8.1): a real face, made once from a still by tools/portraits. Its library holds the
/// face's expressions, frontal (the mouth from closed to wide open, smiling or round; the lids half and wholly
/// shut), and, for a grid of head poses, where each point of the turned face lies on the frontal one. A pose is
/// drawn by warping the expression by the pose's flow: no two poses are ever laid over each other, so nothing
/// shows twice.
public final class PortraitHead: HeadModel, @unchecked Sendable {
    /// portrait.json: the library's grids and where its images go.
    public struct Index: Decodable, Sendable, Equatable {
        /// The portrait's size in pixels.
        public let size: [Int]
        /// Where the expressions' images lie on the portrait: x, y (from the top left), width, height, pixels.
        public let patch: [Int]
        /// The mouth's openness and roundness of the expressions `o<i>r<j>`, 0 to 1.
        public let open: [Float]
        public let round: [Float]
        /// The poses of the flows, in degrees, as the model that made them counts them: yaw positive turns the
        /// face to the portrait's left, pitch positive bows it.
        public let yaw: [Float]
        public let pitch: [Float]
        /// Each flow's size, width then height.
        public let flowSize: [Int]
        /// The eyes' band, where a blink lays the shut lids: x0, y0, x1, y1, 0 to 1 of the portrait, y down.
        public let eyes: [Float]
        /// The head's box, hair included, down to the chin, likewise: the window frames it.
        public let head: [Float]
        /// The expressions' names, as their files.
        public let expressions: [String]
        /// The size of the expressions' flows (spec, § 8.1), width then height, and where they lie: x0, y0, x1,
        /// y1, 0 to 1 of the portrait (the moving face only).
        public let expressionFlowSize: [Int]
        public let expressionFlowBox: [Float]
        /// Where the mouth's inside lies (cavity.png, upper.png, lower.jpg): x0, y0, x1, y1, 0 to 1 of the portrait.
        public let mouthBox: [Float]
        /// How far each expression's jaw has gone down, below the face at rest's, in the portrait's heights: the
        /// lower lip, in its middle. The inside's lower teeth go down with it.
        public let jaw: [Float]
        /// The jaw of the expression the inside comes from, the widest open.
        public let insideJaw: Float
        /// The size of the points' surface (surface.bin), width then height.
        public let surfaceSize: [Int]
        /// Where the loops around the eyes and the mouth lie (rings.bin): x0, y0, x1, y1, 0 to 1 of the portrait;
        /// their size, width then height.
        public let ringsBox: [Float]
        public let ringsSize: [Int]

        public init(
            size: [Int], patch: [Int], open: [Float], round: [Float], yaw: [Float], pitch: [Float], flowSize: [Int],
            eyes: [Float], head: [Float], expressions: [String], expressionFlowSize: [Int],
            expressionFlowBox: [Float], mouthBox: [Float], jaw: [Float], insideJaw: Float, surfaceSize: [Int],
            ringsBox: [Float], ringsSize: [Int]
        ) {
            self.size = size
            self.patch = patch
            self.open = open
            self.round = round
            self.yaw = yaw
            self.pitch = pitch
            self.flowSize = flowSize
            self.eyes = eyes
            self.head = head
            self.expressions = expressions
            self.expressionFlowSize = expressionFlowSize
            self.expressionFlowBox = expressionFlowBox
            self.mouthBox = mouthBox
            self.jaw = jaw
            self.insideJaw = insideJaw
            self.surfaceSize = surfaceSize
            self.ringsBox = ringsBox
            self.ringsSize = ringsSize
        }
    }

    /// One of the library's images, and how much of it a frame takes.
    public struct Pick: Equatable, Sendable {
        public let index: Int
        public let weight: Float
    }

    /// What a frame shows (spec, § 8.1): the four expressions around the mouth's state, the lids, the four poses
    /// around the head's, and the tilt.
    public struct Frame: Equatable, Sendable {
        /// Indices into `Index.expressions`.
        public var mouth: [Pick]
        /// 0 open, 0.5 half shut, 1 shut.
        public var lid: Float
        /// Layers of the flows: yaw × pitch.count + pitch.
        public var poses: [Pick]
        /// The tilt, in radians, counter-clockwise on the screen.
        public var roll: Float
        /// How much of the smile's expression shows, over the mouth's.
        public var smile: Float = 0
        /// How far the jaw has gone down (`Index.jaw`), as the expressions mix.
        public var jaw: Float = 0
    }

    public let index: Index
    /// On the system's GPU, shared by every renderer that draws this face.
    let base: MTLTexture
    let expressions: [MTLTexture]
    let matte: MTLTexture
    /// One layer per pose of the grid: rg16Float, the offset in the portrait's 0...1.
    let flows: MTLTexture
    /// The lines the hologram's points follow (spec, § 8.3): the way to the nearest, and its strength.
    let features: MTLTexture
    /// One layer per expression, as `flows`: where each point of the expression lies on the face at rest. A
    /// frame brings the expressions it mixes onto one shape before mixing them, and the points ride on it.
    let moves: MTLTexture
    /// The surface's normals (spec, § 8.3): the hologram's points light up where it turns away.
    let relief: MTLTexture
    /// The mouth's inside (spec, § 8.1), one for the face, whatever the expression: where each expression's own
    /// lies, one layer under the other; the upper teeth, still, and where they hide what lies behind (alpha); the
    /// lower teeth and the tongue, which go down with the jaw.
    let cavity: MTLTexture
    let upper: MTLTexture
    let lower: MTLTexture
    /// The hologram's points' grid (spec, § 8.3), laid over the relief as the 3D heads' mesh was: each point's
    /// way along the surface, in portrait heights (one layer); and how much of the face's skin each point is.
    let surface: MTLTexture
    let skin: MTLTexture
    /// The loops around the eyes and the mouth (spec, § 8.3), as the 3D heads' mesh ran there: the way out from the
    /// feature's edge and that edge's length (one layer), where along its loop (another).
    let rings: MTLTexture

    public var pointCount: Int { 0 }
    public var normals: [SIMD4<Float>] { [] }
    public var pointScale: Float { 1 }
    public func shape(_ pose: FacePose, time: Double) -> [SIMD4<Float>] { [] }
    /// The mouth's damping delays it by about this much: the voice is read as much further ahead.
    public var voiceLead: Double { 0.015 }

    public enum LoadError: Error {
        case unreadable(String)
    }

    /// Reads the portrait in `directory`: its index, its images, its flows. A few hundred milliseconds: off the
    /// main thread.
    public init(directory: URL, device: MTLDevice) throws {
        let json = try Data(contentsOf: directory.appending(path: "portrait.json"))
        index = try JSONDecoder().decode(Index.self, from: json)
        let loader = MTKTextureLoader(device: device)
        let options: [MTKTextureLoader.Option: Any] = [
            .SRGB: false, .textureUsage: MTLTextureUsage.shaderRead.rawValue,
            .textureStorageMode: MTLStorageMode.private.rawValue,
        ]
        func image(_ name: String) throws -> MTLTexture {
            try loader.newTexture(URL: directory.appending(path: name), options: options)
        }
        base = try image("base.jpg")
        expressions = try index.expressions.map { try image("\($0).jpg") }
        matte = try image("matte.png")
        features = try image("features.png")
        relief = try image("relief.png")
        cavity = try image("cavity.png")
        upper = try image("upper.png")
        lower = try image("lower.jpg")
        skin = try image("skin.png")

        flows = try Self.flows(
            directory.appending(path: "flows.bin"), size: index.flowSize, layers: index.yaw.count * index.pitch.count,
            device: device)
        moves = try Self.flows(
            directory.appending(path: "expressions.bin"), size: index.expressionFlowSize,
            layers: index.expressions.count, device: device)
        surface = try Self.flows(
            directory.appending(path: "surface.bin"), size: index.surfaceSize, layers: 1, device: device)
        rings = try Self.flows(directory.appending(path: "rings.bin"), size: index.ringsSize, layers: 2, device: device)
    }

    /// A file of float16 flows, layer after layer, as a 2D array texture of `rg16Float`.
    private static func flows(_ file: URL, size: [Int], layers: Int, device: MTLDevice) throws -> MTLTexture {
        let (width, height) = (size[0], size[1])
        let data = try Data(contentsOf: file)
        let layerBytes = width * height * 2 * MemoryLayout<UInt16>.size
        guard data.count == layerBytes * layers else { throw LoadError.unreadable(file.lastPathComponent) }
        let descriptor = MTLTextureDescriptor()
        descriptor.textureType = .type2DArray
        descriptor.pixelFormat = .rg16Float
        descriptor.width = width
        descriptor.height = height
        descriptor.arrayLength = layers
        descriptor.usage = .shaderRead
        descriptor.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: descriptor) else {
            throw LoadError.unreadable(file.lastPathComponent)
        }
        data.withUnsafeBytes { bytes in
            for layer in 0..<layers {
                texture.replace(
                    region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, slice: layer,
                    withBytes: bytes.baseAddress! + layer * layerBytes, bytesPerRow: width * 4,
                    bytesPerImage: layerBytes)
            }
        }
        return texture
    }

    // MARK: - From the pose to the library

    /// How open the mouth is, 0 to 1, from FaceAnimator's jaw: at rest it barely parts (0.04 to 0.08), speaking
    /// it goes up to about 0.7.
    public static func openness(_ pose: FacePose) -> Float {
        min(max((pose[.jawOpen] - 0.09) / 0.6, 0), 1)
    }

    /// How round the lips are, 0 to 1: the funnel of the rounded vowels (o, ou), 0.7 at most.
    public static func roundness(_ pose: FacePose) -> Float {
        min(max(pose[.mouthFunnel] / 0.6, 0), 1)
    }

    /// How much the face smiles, 0 to 1, beyond its rest (the portrait's own face, which a resting smile of 0.4
    /// stands for): fully, as it answers a person's smile (`FaceAnimator.answeringSmile`).
    public static func smile(_ pose: FacePose) -> Float {
        min(max(((pose[.mouthSmileLeft] + pose[.mouthSmileRight]) / 2 - 0.45) / 0.4, 0), 1)
    }

    /// How shut the lids are, 0 to 1, above their rest.
    public static func lid(_ pose: FacePose) -> Float {
        let closed = max(pose[.eyeBlinkLeft], pose[.eyeBlinkRight])
        return min(max((closed - FaceAnimator.restingLid) / (1 - FaceAnimator.restingLid), 0), 1)
    }

    /// The head's pose as the library counts it, in degrees: the pose the renderer gives a 3D head (the head's
    /// own, then turned towards the viewer by up to 13° sideways and 7° up or down), with the model's signs: its
    /// yaw turns the face to its own right, its pitch bows it, where Visage turns it to the screen's right and
    /// raises it.
    public static func angles(head: SIMD3<Float>, viewer: SIMD2<Float>) -> (yaw: Float, pitch: Float) {
        let degrees: Float = 180 / .pi
        let turn = head.y + viewer.x * 0.22
        let raise = head.x + viewer.y * 0.12
        return (-turn * degrees, -raise * degrees)
    }

    /// The grid's two values around `value` (clamped to the grid), and how far between them it lies.
    static func bracket(_ grid: [Float], _ value: Float) -> (lower: Int, upper: Int, t: Float) {
        guard grid.count > 1 else { return (0, 0, 0) }
        let clamped = min(max(value, grid[0]), grid[grid.count - 1])
        var lower = 0
        while lower < grid.count - 2 && grid[lower + 1] <= clamped { lower += 1 }
        let span = grid[lower + 1] - grid[lower]
        return (lower, lower + 1, span > 0 ? (clamped - grid[lower]) / span : 0)
    }

    /// The mouth as it shows: the jaw's openness and roundness (`state`), the lips shut over them on "p", "b"
    /// and "m" (spec, § 7.1, point 4). The lips are light: the jaw's damping does not hold them back.
    public static func lips(_ state: SIMD2<Float>, pose: FacePose) -> SIMD2<Float> {
        SIMD2(state.x * (1 - min(max(pose[.mouthClose], 0), 1)), state.y)
    }

    /// What the library shows for `pose`, its head turned towards `viewer`; the mouth's openness and roundness
    /// as given (damped by `damp`), or the pose's own, the lips shut over them (`lips`).
    public static func frame(
        _ index: Index, pose: FacePose, viewer: SIMD2<Float>, mouth: SIMD2<Float>? = nil
    ) -> Frame {
        let state = lips(mouth ?? SIMD2(openness(pose), roundness(pose)), pose: pose)
        let open = bracket(index.open, state.x)
        let round = bracket(index.round, state.y)
        func expression(_ o: Int, _ r: Int) -> Int { index.expressions.firstIndex(of: "o\(o)r\(r)") ?? 0 }
        let mouth = [
            Pick(index: expression(open.lower, round.lower), weight: (1 - open.t) * (1 - round.t)),
            Pick(index: expression(open.lower, round.upper), weight: (1 - open.t) * round.t),
            Pick(index: expression(open.upper, round.lower), weight: open.t * (1 - round.t)),
            Pick(index: expression(open.upper, round.upper), weight: open.t * round.t),
        ]
        let (yaw, pitch) = angles(head: pose.head, viewer: viewer)
        let y = bracket(index.yaw, yaw)
        let p = bracket(index.pitch, pitch)
        let columns = index.pitch.count
        let poses = [
            Pick(index: y.lower * columns + p.lower, weight: (1 - y.t) * (1 - p.t)),
            Pick(index: y.lower * columns + p.upper, weight: (1 - y.t) * p.t),
            Pick(index: y.upper * columns + p.lower, weight: y.t * (1 - p.t)),
            Pick(index: y.upper * columns + p.upper, weight: y.t * p.t),
        ]
        // Speaking, the mouth's shapes come first: the smile shows only as it closes.
        let smiling = index.expressions.contains("smile") ? smile(pose) * (1 - min(state.x * 2, 1)) : 0
        func jaw(_ expression: Int) -> Float { expression < index.jaw.count ? index.jaw[expression] : 0 }
        let mouthJaw = mouth.reduce(0) { $0 + $1.weight * jaw($1.index) }
        let smileJaw = index.expressions.firstIndex(of: "smile").map(jaw) ?? 0
        return Frame(
            mouth: mouth, lid: lid(pose), poses: poses, roll: pose.head.z, smile: smiling,
            jaw: mouthJaw + (smileJaw - mouthJaw) * smiling)
    }

    /// How long the mouth takes to follow, in seconds (`damp`).
    public static let mouthSmoothing: Float = 0.025

    /// The mouth's openness and roundness, one step of a jaw with its weight (spec, § 8.1): critically damped,
    /// it never overshoots. Followed as is, the animator's mouth twitched on a photograph; damped in 45 ms, it
    /// lost a third of the syllables and no longer kept time with the voice. In 25 ms, it keeps the 3D heads'
    /// wide movements with fewer jolts; it lags by about 15 ms, which `voiceLead` makes up for. `dt` in seconds.
    public static func damp(
        _ value: SIMD2<Float>, velocity: SIMD2<Float>, towards target: SIMD2<Float>, dt: Float
    ) -> (value: SIMD2<Float>, velocity: SIMD2<Float>) {
        let omega = 2 / mouthSmoothing
        let step = max(dt, 0)
        let x = omega * step
        let decay = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
        let change = value - target
        let push = (velocity + omega * change) * step
        return (target + (change + push) * decay, (velocity - omega * push) * decay)
    }

    /// The images a lid shows: half shut, then shut.
    var halfShut: MTLTexture? { index.expressions.firstIndex(of: "half").map { expressions[$0] } }
    var shut: MTLTexture? { index.expressions.firstIndex(of: "blink").map { expressions[$0] } }
    var smiling: MTLTexture? { index.expressions.firstIndex(of: "smile").map { expressions[$0] } }
    /// The half-shut lids', the shut lids' and the smile's layers among the expressions' flows, or the first's.
    var otherLayers: SIMD3<Float> {
        func layer(_ name: String) -> Float { Float(index.expressions.firstIndex(of: name) ?? 0) }
        return SIMD3(layer("half"), layer("blink"), layer("smile"))
    }
}

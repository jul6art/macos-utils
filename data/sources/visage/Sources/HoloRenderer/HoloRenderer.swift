import CoreGraphics
import FaceAnimation
import Foundation
import Metal
import simd

/// What the hologram looks like (spec, § 8.2, § 9.2).
public struct HoloSettings: Sendable {
    /// The charter's braise by default (docs/charter.md, § 3).
    public var colour = SIMD3<Float>(1.0, 0.788, 0.471)
    public var projector = true
    /// Transparent (alpha 0) for the floating windows; the charter's charbon for the classic one.
    public var background = SIMD4<Float>(0, 0, 0, 0)
    /// From 0, the hologram of points, to 1, the face as a lit, textured surface (§ 8.3). Only the heads
    /// that have surfaces take it.
    public var realism: Float = 0
    /// The layers (§ 8.2, § 9.2): the halo's strength (1 the charter's), the scanlines' and the sweeping
    /// band's (0 none), and the flicker with the rare glitch.
    public var halo: Float = 1
    public var scanlines: Float = 1
    public var glitches = true
    /// Where the viewer stands, seen from the screen (x right, y up, −1 to 1): the head turns towards them
    /// (§ 8.2, point 7, the parallax).
    public var viewer = SIMD2<Float>.zero
    /// A night behind the face (§ 9.4), one of the shader's six (1 to 6), or none (0): a hologram's fine light
    /// is lost on a pale or busy desktop.
    public var backdrop = 0
    /// Where the drawing sits on its screen, in pixels from the screen's bottom left, and the screen's size:
    /// the night is drawn in the screen's coordinates, so that two faces side by side share one.
    public var screenOrigin = SIMD2<Float>.zero
    public var screenSize = SIMD2<Float>.zero

    public init() {}

    public static let charbon = SIMD4<Float>(0.055, 0.047, 0.039, 1)
}

/// Draws a pose: the points into a light buffer, then the hologram's layers onto the target.
public final class HoloRenderer: @unchecked Sendable {
    public let device: MTLDevice
    public let pixelFormat: MTLPixelFormat
    private let queue: MTLCommandQueue
    private let pointPipeline: MTLRenderPipelineState
    private let compositePipeline: MTLRenderPipelineState
    /// The portraits (spec, § 8.1): drawn whole over the light buffer, in place of the points.
    private let portraitPipeline: MTLRenderPipelineState
    private var pointBuffer: MTLBuffer
    private var scene: MTLTexture?

    /// The head drawn: a portrait, or the charter's point head. Set, it shows at once; `fade(to:)` changes it
    /// gently.
    public var model: HeadModel {
        didSet { outgoing = nil }
    }
    /// The head fading out, when it began to (the first frame drawn after the change), and whether a glitch opens
    /// the change.
    private var outgoing: (model: HeadModel, start: Double?, glitch: Bool)?
    /// The portraits' mouth, damped from frame to frame (`PortraitHead.damp`), and when it was: one for whichever
    /// portraits are drawn, as the lips the network reads are every portrait's. Two drawn at once, a bust's poses
    /// as one fades into the next, keep the same mouth.
    private var portraitMouth: (value: SIMD8<Float>, velocity: SIMD8<Float>, time: Double)?
    /// The gesture a bust's pose makes (spec, § 8.4): its clip shows under the portrait's face, which speaks on it.
    /// Set by the bust's driver for each frame; it applies to `model`, never to a head fading out.
    public var gesture: GestureFrame?

    /// How long a change of face takes (spec, § 8.1: a fade, even while it speaks).
    public static let fadeDuration = 0.6

    /// Changes the head over `fadeDuration`: the new one rises as the old one fades, after a brief glitch; a bust
    /// changing poses (spec, § 8.4) fades without it.
    public func fade(to newModel: HeadModel, glitch: Bool = true) {
        let old = model
        model = newModel
        outgoing = (old, nil, glitch)
    }

    /// How much of each head shows, `elapsed` seconds into a change. A bust's poses are the same person, mostly
    /// over each other: the pose going stays longer under the one coming (1 − e², not 1 − e), so that the person
    /// never turns half transparent between the two.
    static func fade(elapsed: Double, bust: Bool = false) -> (incoming: Float, outgoing: Float) {
        let progress = Float(min(max(elapsed / fadeDuration, 0), 1))
        let eased = progress * progress * (3 - 2 * progress)
        return (eased, bust ? 1 - eased * eased : 1 - eased)
    }

    private struct GPUPoint {
        var position: SIMD4<Float>
        var normal: SIMD4<Float>
    }

    /// Same layout as `Uniforms` in the shaders.
    private struct Uniforms {
        var viewProjection: simd_float4x4
        var model: simd_float4x4
        var colour: SIMD4<Float>
        var viewport: SIMD2<Float>
        var time: Float
        var glow: Float
        var flicker: Float
        var pointScale: Float
        var glitch: Float
        var projector: Float
        var realism: Float
        var halo: Float
        var scanlines: Float
        var background: SIMD4<Float>
        var backdrop: Float
        /// The drawing's origin on its screen (x, y, pixels, from the bottom left), and the screen's size.
        var screen: SIMD4<Float>
    }

    public init?(model: HeadModel = PointHeadModel(), pixelFormat: MTLPixelFormat = .bgra8Unorm) {
        self.model = model
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
            let library = try? device.makeLibrary(source: HoloShaders.source, options: nil)
        else { return nil }
        self.device = device
        self.queue = queue
        self.pixelFormat = pixelFormat

        let points = MTLRenderPipelineDescriptor()
        points.vertexFunction = library.makeFunction(name: "pointVertex")
        points.fragmentFunction = library.makeFunction(name: "pointFragment")
        points.colorAttachments[0].pixelFormat = .rgba16Float
        // Light adds up, as light does.
        points.colorAttachments[0].isBlendingEnabled = true
        points.colorAttachments[0].rgbBlendOperation = .add
        points.colorAttachments[0].alphaBlendOperation = .add
        points.colorAttachments[0].sourceRGBBlendFactor = .one
        points.colorAttachments[0].destinationRGBBlendFactor = .one
        points.colorAttachments[0].sourceAlphaBlendFactor = .one
        points.colorAttachments[0].destinationAlphaBlendFactor = .one

        let portraits = MTLRenderPipelineDescriptor()
        portraits.vertexFunction = library.makeFunction(name: "fullscreenVertex")
        portraits.fragmentFunction = library.makeFunction(name: "portraitFragment")
        portraits.colorAttachments[0].pixelFormat = .rgba16Float
        portraits.colorAttachments[0].isBlendingEnabled = true
        portraits.colorAttachments[0].sourceRGBBlendFactor = .one
        portraits.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        portraits.colorAttachments[0].sourceAlphaBlendFactor = .one
        portraits.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha

        let composite = MTLRenderPipelineDescriptor()
        composite.vertexFunction = library.makeFunction(name: "fullscreenVertex")
        composite.fragmentFunction = library.makeFunction(name: "compositeFragment")
        composite.colorAttachments[0].pixelFormat = pixelFormat

        guard let pointPipeline = try? device.makeRenderPipelineState(descriptor: points),
            let compositePipeline = try? device.makeRenderPipelineState(descriptor: composite),
            let portraitPipeline = try? device.makeRenderPipelineState(descriptor: portraits),
            let pointBuffer = device.makeBuffer(
                length: MemoryLayout<GPUPoint>.stride * max(model.pointCount, 1), options: .storageModeShared)
        else { return nil }
        self.pointPipeline = pointPipeline
        self.compositePipeline = compositePipeline
        self.portraitPipeline = portraitPipeline
        self.pointBuffer = pointBuffer
    }

    private func reserve(points: Int) {
        let length = MemoryLayout<GPUPoint>.stride * max(points, 1)
        if pointBuffer.length < length, let buffer = device.makeBuffer(length: length, options: .storageModeShared) {
            pointBuffer = buffer
        }
    }

    // MARK: - Drawing

    /// Encodes the face into `target`.
    public func encode(
        pose: FacePose, time: Double, settings: HoloSettings, into target: MTLTexture, commandBuffer: MTLCommandBuffer
    ) {
        let width = target.width
        let height = target.height
        if scene?.width != width || scene?.height != height {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba16Float, width: width, height: height, mipmapped: false)
            descriptor.usage = [.renderTarget, .shaderRead]
            descriptor.storageMode = .private
            scene = device.makeTexture(descriptor: descriptor)
        }
        guard let scene else { return }

        var weights: (incoming: Float, outgoing: Float) = (1, 0)
        var elapsed = Double.infinity
        var glitching = true
        if let change = outgoing {
            let start = change.start ?? time
            elapsed = time - start
            glitching = change.glitch
            weights = Self.fade(elapsed: elapsed, bust: !change.glitch)
            outgoing = elapsed < Self.fadeDuration ? (change.model, start, change.glitch) : nil
        }
        let fadingOut = weights.outgoing > 0 ? outgoing?.model : nil
        reserve(points: model.pointCount + (fadingOut?.pointCount ?? 0))

        let shaped = model.shape(pose, time: time)
        let normals = model.normals
        let count = min(shaped.count, normals.count)
        let gpu = pointBuffer.contents().bindMemory(
            to: GPUPoint.self, capacity: pointBuffer.length / MemoryLayout<GPUPoint>.stride)
        for index in 0..<count {
            var normal = normals[index]
            normal.w *= weights.incoming
            gpu[index] = GPUPoint(position: shaped[index], normal: normal)
        }
        // The old head, after the new one in the same buffer, at its own point size.
        var outgoingCount = 0
        if let fadingOut {
            let oldShaped = fadingOut.shape(pose, time: time)
            let oldNormals = fadingOut.normals
            let sizeRatio = fadingOut.pointScale / model.pointScale
            outgoingCount = min(oldShaped.count, oldNormals.count)
            for index in 0..<outgoingCount {
                var position = oldShaped[index]
                position.w *= sizeRatio
                var normal = oldNormals[index]
                normal.w *= weights.outgoing
                gpu[count + index] = GPUPoint(position: position, normal: normal)
            }
        }

        var uniforms = Uniforms(
            viewProjection: Self.viewProjection(aspect: Float(width) / Float(height)),
            model: Self.model(head: pose.head, viewer: settings.viewer), colour: SIMD4(settings.colour, 1),
            viewport: SIMD2(Float(width), Float(height)), time: Float(time), glow: pose.glow,
            flicker: settings.glitches ? Self.flicker(time) : 1,
            pointScale: Float(height) * 0.0062 * model.pointScale,
            glitch: settings.glitches ? (elapsed < 0.1 && glitching ? 1 : Self.glitch(time)) : 0,
            projector: settings.projector ? 1 : 0,
            realism: model is PortraitHead ? settings.realism : 0,
            halo: settings.halo, scanlines: settings.scanlines, background: settings.background,
            backdrop: Float(settings.backdrop),
            screen: settings.screenSize.y > 0
                ? SIMD4(lowHalf: settings.screenOrigin, highHalf: settings.screenSize)
                : SIMD4(0, 0, Float(width), Float(height)))

        let light = MTLRenderPassDescriptor()
        light.colorAttachments[0].texture = scene
        light.colorAttachments[0].loadAction = .clear
        light.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        light.colorAttachments[0].storeAction = .store
        if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: light) {
            // The portraits first, the one fading out under the one coming in; a gesture, on the one coming in.
            let mouth = dampedMouth(towards: PortraitHead.mouth(pose), time: time)
            let portraits: [(PortraitHead?, Float, GestureFrame?)] = [
                (fadingOut as? PortraitHead, weights.outgoing, nil),
                (model as? PortraitHead, weights.incoming, gesture),
            ]
            for case let (portrait?, opacity, gesture) in portraits where opacity > 0 {
                drawPortrait(
                    portrait, pose: pose, mouth: mouth, gesture: gesture, settings: settings, opacity: opacity,
                    uniforms: uniforms, encoder: encoder)
            }
            encoder.setVertexBuffer(pointBuffer, offset: 0, index: 0)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
            encoder.setRenderPipelineState(pointPipeline)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
            if count + outgoingCount > 0 {
                encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: count + outgoingCount)
            }
            encoder.endEncoding()
        }

        let final = MTLRenderPassDescriptor()
        final.colorAttachments[0].texture = target
        final.colorAttachments[0].loadAction = .clear
        final.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        final.colorAttachments[0].storeAction = .store
        if let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: final) {
            encoder.setRenderPipelineState(compositePipeline)
            encoder.setFragmentTexture(scene, index: 0)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 1)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
        }
    }

    /// Same layout as `PortraitUniforms` in the shaders.
    private struct PortraitUniforms {
        var fit: SIMD4<Float>
        var patch: SIMD4<Float>
        var eyes: SIMD4<Float>
        var mouth: SIMD4<Float>
        var poseWeights: SIMD4<Float>
        var poseLayers: SIMD4<Float>
        var mouthLayers: SIMD4<Float>
        var extras: SIMD4<Float>
        var flowBox: SIMD4<Float>
        var colour: SIMD4<Float>
        var roll: SIMD4<Float>
        var mouthBox: SIMD4<Float>
        var inside: SIMD4<Float>
        var gesture: SIMD4<Float>
        var faceX: SIMD4<Float>
        var faceY: SIMD4<Float>
        var oval: SIMD4<Float>
        var brows: SIMD4<Float>
        var lid: Float
        var realism: Float
        var opacity: Float
        var glow: Float
        var aspect: Float
        var density: Float
        var time: Float
        var lines: Float
    }

    /// The portraits' mouth at `time`, damped once per frame however many portraits are drawn.
    private func dampedMouth(towards target: SIMD8<Float>, time: Double) -> SIMD8<Float> {
        if let previous = portraitMouth, previous.time == time { return previous.value }
        let mouth =
            portraitMouth.map {
                PortraitHead.damp(
                    $0.value, velocity: $0.velocity, towards: target, dt: Float(min(max(time - $0.time, 0), 0.1)))
            } ?? (target, .zero)
        portraitMouth = (mouth.value, mouth.velocity, time)
        return mouth.value
    }

    /// A portrait into the light buffer (spec, § 8.1): its expression and pose for `pose`, turned towards the
    /// viewer, fitted to the frame as the 3D head was. A bust's pose (spec, § 8.4) never tilts its whole picture;
    /// under a gesture, its head holds still on the clip's, which moves it.
    private func drawPortrait(
        _ portrait: PortraitHead, pose: FacePose, mouth: SIMD8<Float>, gesture: GestureFrame?, settings: HoloSettings,
        opacity: Float, uniforms: Uniforms, encoder: MTLRenderCommandEncoder
    ) {
        let index = portrait.index
        let still = 1 - (gesture?.weight ?? 0)
        var pose = pose
        pose.head *= still
        if index.frame != nil { pose.head.z = 0 }
        let frame = PortraitHead.frame(index, pose: pose, viewer: settings.viewer * still, mouth: mouth)
        let size = SIMD2(Float(index.size[0]), Float(index.size[1]))
        let patch = SIMD4(
            Float(index.patch[0]) / size.x, Float(index.patch[1]) / size.y, Float(index.patch[2]) / size.x,
            Float(index.patch[3]) / size.y)
        func vector(_ picks: [PortraitHead.Pick], _ value: (PortraitHead.Pick) -> Float) -> SIMD4<Float> {
            SIMD4(value(picks[0]), value(picks[1]), value(picks[2]), value(picks[3]))
        }
        var portraitUniforms = PortraitUniforms(
            fit: Self.portraitFit(
                viewport: uniforms.viewport, portrait: size,
                head: SIMD4(index.head[0], index.head[1], index.head[2], index.head[3]),
                frame: index.frame.map { SIMD4($0[0], $0[1], $0[2], $0[3]) }),
            patch: patch,
            eyes: SIMD4(index.eyes[0], index.eyes[1], index.eyes[2], index.eyes[3]),
            mouth: vector(frame.mouth) { $0.weight }, poseWeights: vector(frame.poses) { $0.weight },
            poseLayers: vector(frame.poses) { Float($0.index) }, mouthLayers: vector(frame.mouth) { Float($0.index) },
            extras: SIMD4(portrait.otherLayers, frame.smile),
            flowBox: SIMD4(
                index.expressionFlowBox[0], index.expressionFlowBox[1], index.expressionFlowBox[2],
                index.expressionFlowBox[3]), colour: uniforms.colour,
            roll: SIMD4(cos(frame.roll), sin(frame.roll), 0.5, 0.8),
            mouthBox: SIMD4(index.mouthBox[0], index.mouthBox[1], index.mouthBox[2], index.mouthBox[3]),
            inside: SIMD4(frame.jaw, index.insideJaw, Float(index.expressions.count), index.tilt ?? 0),
            gesture: SIMD4(
                gesture?.weight ?? 0, Float(gesture?.frame ?? 0), gesture.map { $0.gesture.index.oval[4] } ?? 0, 0),
            faceX: Self.face(gesture, row: 0), faceY: Self.face(gesture, row: 1),
            oval: gesture.map {
                SIMD4(
                    $0.gesture.index.oval[0], $0.gesture.index.oval[1], $0.gesture.index.oval[2],
                    $0.gesture.index.oval[3])
            } ?? .zero,
            brows: SIMD4(portrait.browLayer, frame.brow, 0, 0),
            lid: frame.lid, realism: settings.realism,
            opacity: opacity, glow: uniforms.glow, aspect: size.x / size.y, density: Self.portraitDensity,
            time: uniforms.time, lines: Self.portraitLines)
        encoder.setRenderPipelineState(portraitPipeline)
        encoder.setFragmentBytes(&portraitUniforms, length: MemoryLayout<PortraitUniforms>.stride, index: 0)
        encoder.setFragmentTexture(portrait.base, index: 0)
        for (slot, pick) in frame.mouth.enumerated() {
            encoder.setFragmentTexture(portrait.expressions[pick.index], index: 1 + slot)
        }
        encoder.setFragmentTexture(portrait.halfShut ?? portrait.base, index: 5)
        encoder.setFragmentTexture(portrait.shut ?? portrait.base, index: 6)
        encoder.setFragmentTexture(portrait.matte, index: 7)
        encoder.setFragmentTexture(portrait.flows, index: 8)
        encoder.setFragmentTexture(portrait.features, index: 9)
        encoder.setFragmentTexture(portrait.moves, index: 10)
        encoder.setFragmentTexture(portrait.relief, index: 11)
        encoder.setFragmentTexture(portrait.smiling ?? portrait.base, index: 12)
        encoder.setFragmentTexture(portrait.cavity, index: 13)
        encoder.setFragmentTexture(portrait.upper, index: 14)
        encoder.setFragmentTexture(portrait.lower, index: 15)
        encoder.setFragmentTexture(portrait.surface, index: 16)
        encoder.setFragmentTexture(portrait.skin, index: 17)
        // Without a gesture, its textures are the portrait's own: bound, never read.
        encoder.setFragmentTexture(gesture?.picture ?? portrait.base, index: 18)
        encoder.setFragmentTexture(gesture?.gesture.flows ?? portrait.flows, index: 19)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }

    /// A row of the affine taking the gesture's frame to its pose's still, where the face lies: a, b, c (`row` 0)
    /// or d, e, f (1).
    private static func face(_ gesture: GestureFrame?, row: Int) -> SIMD4<Float> {
        guard let gesture, gesture.frame < gesture.gesture.index.faces.count else {
            return row == 0 ? SIMD4(1, 0, 0, 0) : SIMD4(0, 1, 0, 0)
        }
        let affine = gesture.gesture.index.faces[gesture.frame]
        return SIMD4(affine[3 * row], affine[3 * row + 1], affine[3 * row + 2], 0)
    }

    /// The hologram's points (spec, § 8.3), per height of the portrait, along its surface: about 13 pixels apart
    /// on a 1,008-pixel portrait where it faces the viewer, as the 3D heads' were, closer where it turns away; on
    /// the features' lines, about 9, as beads rather than a line.
    static let portraitDensity: Float = 75
    static let portraitLines: Float = 115

    /// The frame's 0...1 to the portrait's (scale, offset): the head, hair included, at most 62 % of the frame's
    /// height and 80 % of its width, its top 12 % below the frame's, centred across. The portrait's own edges fade
    /// out in the shader: a still cut at the top of the hair, or the shoulders, never ends on a line. A bust's
    /// `frame` (spec, § 8.4) is fitted whole instead, as large as the window allows, centred both ways.
    static func portraitFit(
        viewport: SIMD2<Float>, portrait: SIMD2<Float>, head: SIMD4<Float>, frame: SIMD4<Float>? = nil
    ) -> SIMD4<Float> {
        let aspect = viewport.x / max(viewport.y, 1)
        let imageAspect = portrait.x / portrait.y
        if let frame {
            let size = SIMD2(frame.z - frame.x, frame.w - frame.y)
            let zoom = min(1 / size.y, aspect / (size.x * imageAspect))
            let scale = SIMD2<Float>(aspect / (zoom * imageAspect), 1 / zoom)
            let origin = SIMD2<Float>(
                0.5 - (frame.x + frame.z) / 2 / scale.x, 0.5 - (frame.y + frame.w) / 2 / scale.y)
            return SIMD4(lowHalf: scale, highHalf: -origin * scale)
        }
        let size = SIMD2(head.z - head.x, head.w - head.y)
        // The portrait's height, in heights of the frame.
        let zoom = min(0.62 / size.y, 0.8 * aspect / (size.x * imageAspect))
        let scale = SIMD2<Float>(aspect / (zoom * imageAspect), 1 / zoom)
        // Where the portrait's top left corner lands in the frame.
        let origin = SIMD2<Float>(0.5 - (head.x + head.z) / 2 / scale.x, 0.12 - head.y / scale.y)
        return SIMD4(lowHalf: scale, highHalf: -origin * scale)
    }

    /// Renders one frame offscreen: snapshots, and the offline video.
    public func image(pose: FacePose, time: Double, settings: HoloSettings, width: Int, height: Int) -> CGImage? {
        guard let pixels = renderPixels(pose: pose, time: time, settings: settings, width: width, height: height),
            let provider = CGDataProvider(data: pixels as CFData)
        else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(
                rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }

    /// BGRA, premultiplied, row after row.
    public func renderPixels(pose: FacePose, time: Double, settings: HoloSettings, width: Int, height: Int) -> Data? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: pixelFormat, width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget]
        descriptor.storageMode = .shared
        guard let target = device.makeTexture(descriptor: descriptor),
            let commandBuffer = queue.makeCommandBuffer()
        else { return nil }
        encode(pose: pose, time: time, settings: settings, into: target, commandBuffer: commandBuffer)
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        var data = Data(count: width * height * 4)
        data.withUnsafeMutableBytes { bytes in
            target.getBytes(
                bytes.baseAddress!, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        return data
    }

    public func makeCommandBuffer() -> MTLCommandBuffer? { queue.makeCommandBuffer() }

    // MARK: - Camera and light

    /// The face's own window, 420 by 520: narrower, the head is fitted to the width.
    static let frameAspect: Float = 420.0 / 520.0

    /// A slightly long lens, looking at the face from the front; head and neck fill the frame's height, or
    /// its width when it is narrower than the face's own window: the head stays whole and centred, however
    /// the window is shaped (half a screen, a whole one, a thin column).
    static func viewProjection(aspect: Float) -> simd_float4x4 {
        let fovY: Float = 28 * .pi / 180
        let distance: Float = 6.4
        let centreY: Float = -0.35
        let scaleY = 1 / tan(fovY / 2) * min(1, aspect / frameAspect)
        let scaleX = scaleY / aspect
        let near: Float = 1
        let far: Float = 20
        let projection = simd_float4x4(
            SIMD4(scaleX, 0, 0, 0), SIMD4(0, scaleY, 0, 0), SIMD4(0, 0, far / (near - far), -1),
            SIMD4(0, 0, far * near / (near - far), 0))
        let view = simd_float4x4(
            SIMD4(1, 0, 0, 0), SIMD4(0, 1, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(0, -centreY, -distance, 1))
        return projection * view
    }

    /// The head's rotation, about the top of the neck.
    private static func model(head: SIMD3<Float>, viewer: SIMD2<Float> = .zero) -> simd_float4x4 {
        let pivot = SIMD3<Float>(0, -0.4, 0)
        // The head turns towards the viewer, by up to 13° sideways and 7° up or down, as a face that follows
        // you. It first turned the other way, as an object behind glass shows its side to who moves: the
        // face seemed to look away from the person, on both axes (2026-11-28).
        let parallax =
            simd_quatf(angle: -viewer.y * 0.12, axis: SIMD3(1, 0, 0))
            * simd_quatf(angle: viewer.x * 0.22, axis: SIMD3(0, 1, 0))
        let rotation =
            parallax * simd_quatf(angle: head.z, axis: SIMD3(0, 0, 1)) * simd_quatf(angle: head.y, axis: SIMD3(0, 1, 0))
            * simd_quatf(angle: -head.x, axis: SIMD3(1, 0, 0))
        var model = simd_float4x4(rotation)
        let moved = pivot - rotation.act(pivot)
        model.columns.3 = SIMD4(moved, 1)
        return model
    }

    /// A light that is never quite steady, and dips now and then.
    private static func flicker(_ time: Double) -> Float {
        let tick = floor(time * 30)
        let dip = fract(sin(tick * 12.9898) * 43_758.5453) > 0.95 ? 0.1 : 0
        return Float(0.97 + 0.03 * sin(time * 7.3) - dip)
    }

    /// The rare glitch: about once every 47 s, for a tenth of a second (§ 7.2: at most once a minute).
    private static func glitch(_ time: Double) -> Float {
        time.truncatingRemainder(dividingBy: 47) < 0.12 && time > 1 ? 1 : 0
    }

    private static func fract(_ value: Double) -> Double { value - floor(value) }
}

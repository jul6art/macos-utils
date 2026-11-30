import AppKit
import AudioSource
import FaceAnimation
import HoloRenderer
import MetalKit
import QuartzCore
import Shared
import SwiftUI
import VoiceAnalysis

/// Drives a face on screen: at each displayed frame, which sound will be heard at that instant, the voice
/// read `anticipation` ahead of it, the animation, the hologram (spec, § 7.1, point 9). As a `preview`
/// (the settings', the welcome's), it hears nothing: the selected face at rest, on charbon, as the settings
/// make it.
@MainActor
final class FaceDriver: NSObject, MTKViewDelegate {
    let renderer: HoloRenderer?
    private let model: AppModel
    /// The face it drives; the preview follows the selected one.
    private let slot: FaceSlot?
    private let preview: Bool
    private let voice = LiveVoice()
    /// The person's last wave this face answered (`CameraTracker.lastWave`).
    private var answeredWave = CACurrentMediaTime()
    private let animator = FaceAnimator(seed: UInt32(truncatingIfNeeded: Int(Date().timeIntervalSince1970)))
    private weak var attached: AudioCapture?
    private var lastDraw: CFTimeInterval = 0
    /// The viewer's place, eased between the camera's ten readings a second.
    private var viewer = SIMD2<Float>.zero
    /// Where the conversation stands: speaking, listening, thinking, waiting (spec, § 7.2).
    private var conversation = ConversationTracker()
    private let start = CACurrentMediaTime()
    /// A bust's director and gestures (spec, § 8.4), when the face shows its bust.
    var stage: BustStage?

    init(model: AppModel, slot: FaceSlot? = nil, preview: Bool = false) {
        self.model = model
        self.slot = slot
        self.preview = preview
        // A face showing its bust starts on its first pose: the bust itself then takes over, unseen.
        let face = slot ?? model.selected
        renderer = HoloRenderer(model: FaceLibrary.head(id: face.faceID, bust: face.showsBust))
    }

    nonisolated func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    nonisolated func draw(in view: MTKView) {
        MainActor.assumeIsolated { render(in: view) }
    }

    private func render(in view: MTKView) {
        // A preview whose window is closed draws nothing.
        if preview, view.window?.isVisible != true { return }
        guard let renderer, let drawable = view.currentDrawable, let commandBuffer = renderer.makeCommandBuffer()
        else { return }
        let now = CACurrentMediaTime()
        let dt = lastDraw == 0 ? 1.0 / 60 : min(now - lastDraw, 0.1)
        lastDraw = now

        let face = slot ?? model.selected
        let capture = preview ? nil : face.connection.capture
        if capture !== attached {
            attached = capture
            voice.attach(capture)
        }

        var frame: VoiceFrame?
        // The learnt lips, of the instant heard: the network learnt when lips move, ahead of their sound. Only the
        // portrait's damping is made up for (`voiceLead`), when the analysis has them that far.
        var lips: [Float]?
        if let capture, face.connection.state == .connected {
            // The instant this frame will be on screen, and the sound heard then.
            let displayed =
                HostClock.now + HostClock.hostTime(seconds: 1 / Double(max(view.preferredFramesPerSecond, 1)))
            let extraLatency = Double(model.extraLatencyMilliseconds) / 1000
            if let heard = capture.heardFrame(at: displayed, extraLatency: extraLatency) {
                let lead = Double(model.anticipationMilliseconds) / 1000 + renderer.model.voiceLead
                let ahead = heard + lead * capture.sampleRate
                // Never past the analysis: a sound passed through (Siri) gives it no lead to read ahead in.
                frame = voice.frame(atHop: min(Int(ahead) / voice.hopFrames, voice.latestHop))
                let damped = heard + renderer.model.voiceLead * capture.sampleRate
                for instant in [damped, heard] {
                    if let mouth = voice.frame(atHop: Int(instant) / voice.hopFrames)?.mouth, !mouth.isEmpty {
                        lips = mouth
                        break
                    }
                }
                // A sound heard as it is captured (Siri's, a voice mode's) gives the network no 100 ms to hear past
                // it: the lips heard up to the instant (`LipReader.now`), never past the analysis.
                if lips == nil,
                    let mouth = voice.frame(atHop: min(Int(damped) / voice.hopFrames, voice.latestHop))?.mouthNow,
                    !mouth.isEmpty
                {
                    lips = mouth
                }
            }
        }
        let heard = preview || !model.microphone ? nil : model.microphoneLevel.personVoiced
        let moment =
            preview
            ? ConversationMoment.waiting
            : conversation.update(
                dt: dt, aiVoiced: frame.map { $0.sound != .silence } == true,
                appListening: face.connection.appListening, personVoiced: heard)
        let seen = model.camera ? model.cameraTracker.position : nil
        animator.lookAt = seen
        animator.viewerSmiles = model.camera && !preview && model.cameraTracker.smiling
        if model.camera, !preview, model.cameraTracker.lastWave > answeredWave {
            answeredWave = model.cameraTracker.lastWave
            animator.greet()
        }
        viewer += ((seen ?? .zero) - viewer) * Float(min(1, dt / 0.25))
        let pose = animator.update(dt: dt, voice: frame, moment: moment, heard: heard, lips: lips)
        // Full rate while it speaks, half otherwise (spec, § 7.2: economy).
        view.preferredFramesPerSecond = moment == .speaking ? 60 : 30

        var settings = HoloSettings()
        if face.windowMode == .classic || preview { settings.background = HoloSettings.charbon }
        settings.realism = Float(face.realism)
        settings.colour = face.holoColour.rgb
        settings.halo = Float(face.halo)
        settings.scanlines = Float(face.scanlines)
        settings.projector = face.projector
        settings.glitches = face.glitches
        settings.viewer = viewer
        settings.backdrop = face.backdrop.rawValue
        // The night is drawn in the screen's coordinates: two faces side by side share one.
        if face.backdrop != .none, let window = view.window, let screen = window.screen {
            let scale = Float(screen.backingScaleFactor)
            let frame = window.convertToScreen(view.convert(view.bounds, to: nil))
            settings.screenOrigin =
                SIMD2(
                    Float(frame.minX - screen.frame.minX), Float(frame.minY - screen.frame.minY)) * scale
            settings.screenSize = SIMD2(Float(screen.frame.width), Float(screen.frame.height)) * scale
        }
        stage?.update(dt: dt, aiVoiced: frame.map { $0.sound != .silence } == true, renderer: renderer)
        renderer.encode(
            pose: pose, time: now - start, settings: settings, into: drawable.texture, commandBuffer: commandBuffer)
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
}

/// The hologram's view: a Metal view with a clear background, so the face floats on the desktop.
struct HoloView: NSViewRepresentable {
    let driver: FaceDriver

    func makeNSView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: driver.renderer?.device)
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        view.framebufferOnly = true
        view.layer?.isOpaque = false
        view.preferredFramesPerSecond = 30
        view.delegate = driver
        return view
    }

    func updateNSView(_ view: MTKView, context: Context) {}
}

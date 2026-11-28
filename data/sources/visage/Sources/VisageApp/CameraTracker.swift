import AVFoundation
import FaceAnimation
import QuartzCore
import Vision
import os

private let log = Logger(subsystem: "com.devinthehood.visage", category: "camera")

/// The camera option (spec, § 7.1, point 7; § 8.2, point 7): where the person in front of the screen is,
/// whether they smile, whether they wave, found by Vision ten times a second. Nothing is recorded: each
/// image is read, then dropped.
final class CameraTracker: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    enum Access: Sendable {
        case allowed
        case denied
        case noCamera
    }

    /// Where the person is, seen from the screen (`position(of:)`); nil while none is seen, after a second and
    /// a half, and as soon as the camera stops sending images (turned off, taken by another app, the lid
    /// shut): what it saw last no longer holds, the face smiled on to a smile long gone (2026-11-29).
    var position: SIMD2<Float>? { lock.withLock { seen } }
    /// Whether they smile (`SmileReader`).
    var smiling: Bool { lock.withLock { smile.smiling && seen != nil } }
    /// Called under `lock`.
    private var seen: SIMD2<Float>? { CACurrentMediaTime() - lastSeen > 1.5 ? nil : latest }
    /// When they last waved (`WaveReader`), on `CACurrentMediaTime`'s clock: each face answers each sign once.
    var lastWave: CFTimeInterval { lock.withLock { waved } }

    private let lock = NSLock()
    private var latest: SIMD2<Float>?
    private var smile = SmileReader()
    private var wave = WaveReader()
    private var waved: CFTimeInterval = 0
    private var lastSeen: CFTimeInterval = 0
    private var lastAnalysis: CFTimeInterval = 0
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "visage.camera")

    /// Asks for the camera if need be, then starts.
    func start() async -> Access {
        guard await AVCaptureDevice.requestAccess(for: .video) else { return .denied }
        guard let device = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: device)
        else { return .noCamera }
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        let session = session
        queue.sync {
            session.beginConfiguration()
            // Big enough for the lips' corners and a hand's fingers, small enough to read ten times a second.
            session.sessionPreset = .medium
            if session.canAddInput(input) { session.addInput(input) }
            if session.canAddOutput(output) { session.addOutput(output) }
            // The image as the camera sees it, never mirrored: macOS mirrored the built-in camera's frames on
            // its own, and the face looked away from the person, to the other side (2026-11-28).
            if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = false
            }
            session.commitConfiguration()
            session.startRunning()
        }
        return .allowed
    }

    func stop() {
        let session = session
        queue.async {
            session.stopRunning()
            session.inputs.forEach(session.removeInput)
            session.outputs.forEach(session.removeOutput)
        }
        lock.withLock { latest = nil }
    }

    func captureOutput(
        _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection
    ) {
        let now = CACurrentMediaTime()
        guard now - lastAnalysis >= 0.1, let image = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastAnalysis = now
        let faces = VNDetectFaceLandmarksRequest()
        let hands = VNDetectHumanHandPoseRequest()
        hands.maximumHandCount = 2
        try? VNImageRequestHandler(cvPixelBuffer: image, orientation: .up).perform([faces, hands])
        let face = faces.results?.max { $0.boundingBox.width < $1.boundingBox.width }
        let mouth = face.flatMap { Self.mouth(of: $0) }
        let raised =
            face.map { face in (hands.results ?? []).contains { Self.isRaised($0, by: face.boundingBox) } } ?? false
        lock.withLock {
            if let face {
                let found = Self.position(of: face.boundingBox)
                latest = latest.map { $0 + (found - $0) * 0.5 } ?? found
                lastSeen = now
                if let mouth { _ = smile.read(width: mouth.width, lift: mouth.lift) }
                if wave.read(raised: raised, time: now) {
                    waved = now
                    log.notice("A wave seen")
                }
            } else if now - lastSeen > 1.5 {
                latest = nil
            }
        }
    }

    /// The mouth's width over the face's, and how far its corners stand above the lips' middle, over the
    /// face's height (`SmileReader`).
    static func mouth(of face: VNFaceObservation) -> (width: Float, lift: Float)? {
        guard let lips = face.landmarks?.outerLips?.normalizedPoints, lips.count >= 6 else { return nil }
        guard let left = lips.min(by: { $0.x < $1.x }), let right = lips.max(by: { $0.x < $1.x }) else { return nil }
        let middle = lips.reduce(0) { $0 + $1.y } / CGFloat(lips.count)
        return (Float(right.x - left.x), Float((left.y + right.y) / 2 - middle))
    }

    /// An open hand raised: its wrist at the shoulder's height or above, three of its four fingers seen
    /// pointing up. A hand waving blurs, and few raise it as high as their face: the wrist above the chin and
    /// four fingertips sure of themselves missed most waves (2026-11-28).
    static func isRaised(_ hand: VNHumanHandPoseObservation, by face: CGRect) -> Bool {
        guard let points = try? hand.recognizedPoints(.all), let wrist = points[.wrist], wrist.confidence > 0.2
        else { return false }
        let tips: [VNHumanHandPoseObservation.JointName] = [.indexTip, .middleTip, .ringTip, .littleTip]
        let up = tips.filter { tip in
            guard let point = points[tip], point.confidence > 0.2 else { return false }
            return point.location.y > wrist.location.y + 0.2 * face.height
        }
        return wrist.location.y > face.minY - 0.6 * face.height && up.count >= 3
    }

    /// A face's box in the camera's image (Vision's: from 0 to 1, origin at the bottom left, never mirrored)
    /// to where the person stands, seen from the screen: x to the screen's right, y up, each from −1 to 1.
    /// The camera faces them: their right is the image's left.
    static func position(of box: CGRect) -> SIMD2<Float> {
        SIMD2(Float(0.5 - box.midX) * 2, Float(box.midY - 0.5) * 2)
    }
}

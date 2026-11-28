import FaceAnimation
import Foundation
import simd

/// What the renderer draws (spec, § 8.1): the charter's point head, as points each with a normal and a
/// brightness, shaped by a pose; or a portrait (`PortraitHead`), which has no points and is drawn whole.
public protocol HeadModel: AnyObject, Sendable {
    var pointCount: Int { get }
    /// Per point: the normal (xyz) and the brightness (w).
    var normals: [SIMD4<Float>] { get }
    /// Size of a point relative to the renderer's default: dense clouds take smaller points.
    var pointScale: Float { get }
    /// Per point: the position (xyz) and the size (w), for this pose.
    func shape(_ pose: FacePose, time: Double) -> [SIMD4<Float>]
    /// How much further ahead, in seconds, the face reads the voice: what its own smoothing of the mouth
    /// delays it by.
    var voiceLead: Double { get }
}

extension HeadModel {
    public var voiceLead: Double { 0 }
}

/// The charter's point head (PointHead).
public final class PointHeadModel: HeadModel {
    public let normals: [SIMD4<Float>]
    public var pointCount: Int { normals.count }
    public let pointScale: Float = 1

    public init() {
        normals = PointHead.points.map { SIMD4($0.normal, $0.brightness) }
    }

    public func shape(_ pose: FacePose, time: Double) -> [SIMD4<Float>] {
        PointHead.deform(pose, time: time)
    }
}

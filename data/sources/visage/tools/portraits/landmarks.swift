import AppKit
import Foundation
import Vision

// landmarks <image>…: Vision's face landmarks for each portrait, as JSON (points normalised to the image,
// origin at the bottom left), with the face's box.
var results: [[String: Any]] = []
for path in CommandLine.arguments.dropFirst() {
    guard let image = NSImage(contentsOfFile: path),
        let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    else { continue }
    let request = VNDetectFaceLandmarksRequest()
    try? VNImageRequestHandler(cgImage: cg, orientation: .up).perform([request])
    guard let face = request.results?.first, let marks = face.landmarks else {
        results.append(["path": path, "found": false]); continue
    }
    let box = face.boundingBox
    func points(_ region: VNFaceLandmarkRegion2D?) -> [[Double]] {
        (region?.normalizedPoints ?? []).map { p in
            [Double(box.minX + p.x * box.width), Double(box.minY + p.y * box.height)]
        }
    }
    results.append([
        "path": path, "found": true, "width": cg.width, "height": cg.height,
        "box": [box.minX, box.minY, box.width, box.height],
        "contour": points(marks.faceContour), "leftEye": points(marks.leftEye), "rightEye": points(marks.rightEye),
        "leftBrow": points(marks.leftEyebrow), "rightBrow": points(marks.rightEyebrow), "nose": points(marks.nose),
        "crest": points(marks.noseCrest), "outerLips": points(marks.outerLips), "innerLips": points(marks.innerLips),
        "leftPupil": points(marks.leftPupil), "rightPupil": points(marks.rightPupil),
    ])
}
let data = try JSONSerialization.data(withJSONObject: results, options: [.prettyPrinted])
FileHandle.standardOutput.write(data)

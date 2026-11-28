// mask <photo> <out.png>: the person's matte, by Vision, at the photo's size.
import AppKit
import CoreImage
import Vision

let args = CommandLine.arguments
let url = URL(fileURLWithPath: args[1])
guard let image = CIImage(contentsOf: url) else { fatalError("no image") }
let request = VNGeneratePersonSegmentationRequest()
request.qualityLevel = .accurate
request.outputPixelFormat = kCVPixelFormatType_OneComponent8
try VNImageRequestHandler(ciImage: image).perform([request])
guard let buffer = request.results?.first?.pixelBuffer else { fatalError("no matte") }
var matte = CIImage(cvPixelBuffer: buffer)
matte = matte.transformed(by: CGAffineTransform(scaleX: image.extent.width / matte.extent.width,
                                                y: image.extent.height / matte.extent.height))
let context = CIContext()
let cg = context.createCGImage(matte, from: image.extent, format: .L8, colorSpace: CGColorSpaceCreateDeviceGray())!
let rep = NSBitmapImageRep(cgImage: cg)
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))

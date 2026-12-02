// Lift the subject out of a photo with Apple's on-device Vision framework (what Photos' "lift subject" uses).
// Usage: swift design/icon/lift.swift in.jpg out.png (called by make_icon.py)
import Vision
import CoreImage
import Foundation
let input = URL(fileURLWithPath: CommandLine.arguments[1])
let handler = VNImageRequestHandler(url: input)
let request = VNGenerateForegroundInstanceMaskRequest()
try handler.perform([request])
guard let obs = request.results?.first else { print("no subject found"); exit(1) }
print("instances:", obs.allInstances.count)
let buffer = try obs.generateMaskedImage(ofInstances: obs.allInstances, from: handler, croppedToInstancesExtent: false)
let image = CIImage(cvPixelBuffer: buffer)
try CIContext().writePNGRepresentation(of: image, to: URL(fileURLWithPath: CommandLine.arguments[2]),
                                       format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
print("wrote", CommandLine.arguments[2])

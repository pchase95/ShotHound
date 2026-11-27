import AppKit
import Vision
import CoreImage
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, nil)!
let full = CGImageSourceCreateImageAtIndex(src, 0, nil)!
// crop x,y,w,h (top-left origin)
let c = args[2].split(separator: ",").map { Int($0)! }
let img = full.cropping(to: CGRect(x: c[0], y: c[1], width: c[2], height: c[3]))!
let req = VNGenerateForegroundInstanceMaskRequest()
let handler = VNImageRequestHandler(cgImage: img)
try handler.perform([req])
guard let obs = req.results?.first else { print("no result"); exit(1) }
print("instances:", obs.allInstances.map { $0 })
let ctx = CIContext()
func write(_ ci: CIImage, _ name: String) {
    let cg = ctx.createCGImage(ci, from: ci.extent)!
    let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: name) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(d, cg, nil); CGImageDestinationFinalize(d)
}
for i in obs.allInstances {
    let buf = try obs.generateMaskedImage(ofInstances: [i], from: handler, croppedToInstancesExtent: false)
    write(CIImage(cvPixelBuffer: buf), "inst\(i).png")
}
let all = try obs.generateMaskedImage(ofInstances: obs.allInstances, from: handler, croppedToInstancesExtent: false)
write(CIImage(cvPixelBuffer: all), "all.png")

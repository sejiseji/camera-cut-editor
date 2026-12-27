import Foundation
import AVFoundation
import CoreGraphics
import CoreVideo
import ImageIO

// Only the application's own 640x360 JPEG sequence. No audio track.
let args = CommandLine.arguments
guard args.count == 4, let count = Int(args[3]), (1...1200).contains(count)
else { fatalError("Invalid preview frame count") }
let folder = URL(fileURLWithPath: args[1])
let output = URL(fileURLWithPath: args[2])
let width = 640, height = 360, fps: Int32 = 20
let writer = try AVAssetWriter(outputURL: output, fileType: .mp4)
writer.shouldOptimizeForNetworkUse = true
// The viewport is sRGB. Default H.264 transfer metadata made decoded
// previews brighter; explicitly identify the original transfer and matrix.
var transfer = AVVideoTransferFunction_ITU_R_709_2
if #available(macOS 15.0, *) { transfer = AVVideoTransferFunction_IEC_sRGB }
let colorProperties: [String: Any] = [
    AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
    AVVideoTransferFunctionKey: transfer,
    AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2
]
let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
    AVVideoCodecKey: AVVideoCodecType.h264,
    AVVideoWidthKey: width, AVVideoHeightKey: height,
    AVVideoColorPropertiesKey: colorProperties,
    AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: 2_500_000,
        AVVideoExpectedSourceFrameRateKey: fps,
        AVVideoMaxKeyFrameIntervalKey: Int(fps * 2),
        AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
    ]
])
input.expectsMediaDataInRealTime = false
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input,
    sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
        kCVPixelBufferCGImageCompatibilityKey as String: true,
        kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
    ])
guard writer.canAdd(input) else { fatalError("Video track not supported") }
writer.add(input)
guard writer.startWriting() else { fatalError("Cannot start H.264 writer") }
writer.startSession(atSourceTime: .zero)
guard let pool = adaptor.pixelBufferPool else { fatalError("No pixel buffer pool") }
let space = CGColorSpace(name: CGColorSpace.sRGB)!
for i in 0..<count {
    while !input.isReadyForMoreMediaData {
        if writer.status == .failed { fatalError(String(describing: writer.error)) }
        Thread.sleep(forTimeInterval: 0.003)
    }
    autoreleasepool {
        let url = folder.appendingPathComponent(String(format: "frame_%06d.jpg", i))
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              image.width == width && image.height == height else { fatalError("Invalid JPEG dimensions") }
        var buffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess,
              let buffer else { fatalError("Pixel buffer allocation") }
        CVPixelBufferLockBaseAddress(buffer, [])
        guard let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: width,
            height: height, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { fatalError("Cannot create image context") }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        CVPixelBufferUnlockBaseAddress(buffer, [])
        guard adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(i), timescale: fps))
        else { fatalError("Cannot append source frame") }
    }
}
input.markAsFinished()
let semaphore = DispatchSemaphore(value: 0)
writer.finishWriting { semaphore.signal() }
semaphore.wait()
guard writer.status == .completed else { fatalError(String(describing: writer.error)) }
let asset = AVURLAsset(url: output)
let videos = asset.tracks(withMediaType: .video)
guard videos.count == 1, asset.tracks(withMediaType: .audio).isEmpty,
      videos[0].naturalSize.width == CGFloat(width), videos[0].naturalSize.height == CGFloat(height),
      abs(asset.duration.seconds - Double(count) / Double(fps)) < 0.1
else { fatalError("Encoded media verification failed") }

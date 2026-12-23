import AVFoundation
import SceneKit
import AppKit

// 离线逐帧导出 MP4（画面 + 配乐）
final class Recorder {
    static let fps = 30
    let size: CGSize
    private let writer: AVAssetWriter
    private let video: AVAssetWriterInput
    private let audio: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
    private var frame = 0
    private var format: CMAudioFormatDescription?

    init(url: URL, size: CGSize, scene: SCNScene, camera: SCNNode) throws {
        self.size = size
        try? FileManager.default.removeItem(at: url)
        writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height)])
        audio = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100,
            AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 96000])
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
            kCVPixelBufferWidthKey as String: Int(size.width),
            kCVPixelBufferHeightKey as String: Int(size.height)])
        writer.add(video); writer.add(audio)
        renderer.scene = scene
        renderer.pointOfView = camera
        var d = AudioStreamBasicDescription(mSampleRate: 44100, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked, mBytesPerPacket: 4,
            mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 1, mBitsPerChannel: 32, mReserved: 0)
        CMAudioFormatDescriptionCreate(allocator: nil, asbd: &d, layoutSize: 0, layout: nil,
            magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &format)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
    }

    var ready: Bool { video.isReadyForMoreMediaData && audio.isReadyForMoreMediaData }
    var failed: Bool { writer.status == .failed }

    func append(samples: [Float], header: String, info: String, mark: String) {
        guard let pool = adaptor.pixelBufferPool else { return }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        guard let pb = buffer else { return }
        let image = renderer.snapshot(atTime: Double(frame) / Double(Self.fps), with: size, antialiasingMode: .multisampling4X)
        CVPixelBufferLockBaseAddress(pb, [])
        if let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb), width: Int(size.width), height: Int(size.height),
            bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pb), space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue) {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            image.draw(in: CGRect(origin: .zero, size: size))
            draw(header, size: 28, at: CGPoint(x: 24, y: size.height - 24), top: true)
            if !info.isEmpty { draw(info, size: 22, at: CGPoint(x: 24, y: 64), top: false) }
            draw(mark, size: 16, at: CGPoint(x: 24, y: 20), top: false)
            NSGraphicsContext.restoreGraphicsState()
        }
        CVPixelBufferUnlockBaseAddress(pb, [])
        adaptor.append(pb, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(Self.fps)))
        appendAudio(samples)
        frame += 1
    }

    private func draw(_ text: String, size s: CGFloat, at p: CGPoint, top: Bool) {
        let a = NSAttributedString(string: text, attributes: [.font: NSFont.boldSystemFont(ofSize: s),
                                                              .foregroundColor: NSColor.black])
        let box = a.boundingRect(with: CGSize(width: size.width - 70, height: 500), options: .usesLineFragmentOrigin)
        let y = top ? p.y - box.height - 12 : p.y
        NSColor.white.withAlphaComponent(0.85).setFill()
        NSBezierPath(roundedRect: CGRect(x: p.x - 10, y: y - 6, width: box.width + 20, height: box.height + 12),
                     xRadius: 12, yRadius: 12).fill()
        a.draw(with: CGRect(x: p.x, y: y, width: box.width, height: box.height), options: .usesLineFragmentOrigin)
    }

    private func appendAudio(_ s: [Float]) {
        let bytes = s.count * 4
        var block: CMBlockBuffer?
        CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: bytes, blockAllocator: nil,
            customBlockSource: nil, offsetToData: 0, dataLength: bytes, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        guard let b = block, let f = format else { return }
        s.withUnsafeBytes { raw in
            _ = CMBlockBufferReplaceDataBytes(with: raw.baseAddress!, blockBuffer: b, offsetIntoDestination: 0, dataLength: bytes)
        }
        var sample: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: b, formatDescription: f,
            sampleCount: s.count, presentationTimeStamp: CMTime(value: CMTimeValue(frame * s.count), timescale: 44100),
            packetDescriptions: nil, sampleBufferOut: &sample)
        if let x = sample { audio.append(x) }
    }

    func finish(_ done: @escaping (Bool) -> Void) {
        video.markAsFinished(); audio.markAsFinished()
        writer.finishWriting { [writer] in DispatchQueue.main.async { done(writer.status == .completed) } }
    }
}

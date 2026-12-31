import AVFoundation
import SceneKit
import AppKit
import SwiftUI

// 离线逐帧导出 MP4（画面 + 配乐）
final class Recorder {
    static let fps = 30
    static let scale: CGFloat = 1.5  // 界面按预览尺寸排版，1.5 倍输出
    private var hudKey = ""
    private var hudImage: CGImage?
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
            AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height),
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2],
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: Int(size.width * size.height) * 8]])
        audio = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100,
            AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 96000])
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: video, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
            kCVPixelBufferWidthKey as String: Int(size.width),
            kCVPixelBufferHeightKey as String: Int(size.height)])
        video.expectsMediaDataInRealTime = true
        audio.expectsMediaDataInRealTime = true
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

    private var queue: [[Float]] = []
    private var written = 0  // 已写入的音频采样数
    // 只看视频通道；音频积压超过 2 秒时才停下等它
    var ready: Bool {
        flushAudio()
        return video.isReadyForMoreMediaData && queue.count < Self.fps * 2
    }
    func flushAudio() {
        while !queue.isEmpty && audio.isReadyForMoreMediaData { appendAudio(queue.removeFirst()) }
    }
    var frames: Int { frame }
    func cancel() { writer.cancelWriting() }
    var failed: Bool { writer.status == .failed }

    @MainActor
    func append(samples: [Float], store: Store) {
        guard let pool = adaptor.pixelBufferPool else { return }
        var buffer: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
        guard let pb = buffer, let space = CGColorSpace(name: CGColorSpace.itur_709) else { return }
        let image = renderer.snapshot(atTime: Double(frame) / Double(Self.fps), with: size, antialiasingMode: .multisampling4X)
        CVPixelBufferLockBaseAddress(pb, [])
        // 画进 Rec.709 色彩空间，和文件里的色彩标记一致，避免播放时发灰
        if let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb), width: Int(size.width), height: Int(size.height),
            bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pb), space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue) {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            image.draw(in: CGRect(origin: .zero, size: size))
            if let cam = renderer.pointOfView { drawLabels(store.labels, camera: cam, size: size, scale: Self.scale) }
            NSGraphicsContext.restoreGraphicsState()
            if let hud = overlay(store) { ctx.draw(hud, in: CGRect(origin: .zero, size: size)) }
        }
        CVPixelBufferUnlockBaseAddress(pb, [])
        adaptor.append(pb, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(Self.fps)))
        queue.append(samples)
        flushAudio()
        frame += 1
    }

    // 与预览共用同一套 SwiftUI 界面；内容没变化时复用上一张
    @MainActor
    private func overlay(_ s: Store) -> CGImage? {
        let key = "\(s.route)|\(s.date)|\(s.day)|\(Int(s.progress * 240))|\(s.stamp)|\(s.info)|\(s.summary != nil)|\(s.arrival?.city ?? "")"
        if key == hudKey, let h = hudImage { return h }
        let view = ExportOverlay(s: s)
            .frame(width: size.width / Self.scale, height: size.height / Self.scale)
            .environment(\.exporting, true)
            .environment(\.colorScheme, .light)
        let r = ImageRenderer(content: view)
        r.scale = Self.scale
        hudKey = key; hudImage = r.cgImage
        return hudImage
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
            sampleCount: s.count, presentationTimeStamp: CMTime(value: CMTimeValue(written), timescale: 44100),
            packetDescriptions: nil, sampleBufferOut: &sample)
        if let x = sample { audio.append(x); written += s.count }
    }

    func finish(_ done: @escaping (Bool) -> Void) {
        flushAudio()
        video.markAsFinished(); audio.markAsFinished()
        writer.finishWriting { [writer] in DispatchQueue.main.async { done(writer.status == .completed) } }
    }
}

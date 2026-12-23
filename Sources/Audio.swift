import AVFoundation

// 软件合成器：旋律、和弦表与网页版一致。实时播放和视频导出共用
final class Synth {
    struct Voice { var freq, vol, attack, dur: Double; var wave: Int; var age = 0 }
    let rate = 44100.0
    var mood = 0, style = 0, muted = false, sfxOn = true
    var bpm = 104.0
    var ride: String?
    private var voices: [Voice] = []
    private var toNote = 0, toSfx = 0, step = 0, finalDone = false
    private let lock = NSLock()
    private let chords: [[Int]] = [[60, 64, 67], [59, 62, 67], [57, 60, 64], [57, 60, 65]]
    private let bass = [48, 43, 45, 41]
    private let melody = [[76, 0, 72, 74, 76, 0, 79, 76], [74, 0, 71, 74, 79, 0, 74, 0],
                          [72, 0, 76, 81, 0, 79, 76, 72], [77, 0, 76, 72, 74, 0, 72, 0]]

    func reset() { lock.lock(); voices = []; step = 0; toNote = 0; finalDone = false; mood = 0; ride = nil; lock.unlock() }
    private func hz(_ m: Int) -> Double { 440 * pow(2, Double(m - 69) / 12) }
    // wave: 0 正弦 1 三角 2 锯齿 3 噪声
    private func add(_ wave: Int, _ f: Double, _ dur: Double, _ vol: Double, _ attack: Double = 0.01, delay: Double = 0) {
        voices.append(Voice(freq: f, vol: vol, attack: attack, dur: dur, wave: wave, age: -Int(delay * rate)))
    }
    func chime() {
        lock.lock()
        for (i, f) in [784.0, 988, 1319].enumerated() { add(0, f, 0.9, 0.16, delay: Double(i) * 0.09) }
        lock.unlock()
    }
    private func sequence(_ eighth: Double) {
        let bar = step / 8 % 4, st = step % 8, loop = step / 32
        if mood == 1 {
            var n = melody[bar][st]
            if n > 0 {
                if loop % 2 == 1 && st == 6 { n += 12 }
                if style == 3 { n = n / 12 * 12 + [0, 0, 2, 2, 4, 4, 4, 7, 7, 9, 9, 9][n % 12] }
                add(style == 1 ? 2 : style == 2 ? 0 : 1, hz(n), style == 2 ? 1.1 : 0.45, style == 1 ? 0.06 : 0.14)
            }
            if st == 0 || st == 4 { add(0, hz(bass[bar]), eighth * 3.6, 0.25); add(0, 70, 0.18, 0.3) }
            if st % 2 == 1 { add(3, 0, 0.04, 0.05) }
            if st == 0 { for m in chords[bar] { add(1, hz(m), eighth * 7.5, 0.04, 0.25) } }
        } else if mood == 2 {
            if st == 0 {
                for m in chords[bar] { add(0, hz(m), eighth * 7.5, 0.06, 0.3) }
                add(0, hz(bass[bar]), eighth * 6, 0.2, 0.02)
            }
            if st % 2 == 0 { add(1, hz(chords[bar][st % 3] + 12 + (st >= 4 ? 12 : 0)), 0.5, 0.09) }
        } else if mood == 3 && !finalDone {
            finalDone = true
            for (i, m) in [60, 64, 67, 72, 76].enumerated() { add(1, hz(m), 2.8, 0.12, 0.02, delay: Double(i) * 0.09) }
        }
        step += 1
    }

    func render(_ count: Int) -> [Float] {
        lock.lock(); defer { lock.unlock() }
        var out = [Float](repeating: 0, count: count)
        for i in 0..<count {
            if toNote <= 0 { let e = 60 / bpm / 2; sequence(e); toNote = Int(e * rate) }
            toNote -= 1
            if sfxOn, mood == 1, let r = ride {
                if toSfx <= 0 {
                    toSfx = Int((r == "car" ? 0.13 : r == "train" ? 0.38 : 0.22) * rate)
                    if r == "car" { add(3, 0, 0.1, 0.04); add(0, Double.random(in: 52...60), 0.11, 0.09) }
                    else if r == "train" { add(3, 0, 0.06, 0.09); add(3, 0, 0.06, 0.06, delay: 0.12) }
                    else { add(3, 0, 0.3, 0.03) }
                }
                toSfx -= 1
            }
            var sum = 0.0
            for k in voices.indices {
                let t = Double(voices[k].age) / rate
                voices[k].age += 1
                let v = voices[k]
                if t < 0 || t > v.dur { continue }
                let env = t < v.attack ? t / v.attack : pow(0.001, (t - v.attack) / max(0.01, v.dur - v.attack))
                let p = (v.freq * t).truncatingRemainder(dividingBy: 1)
                let w: Double = v.wave == 0 ? sin(p * 2 * .pi) : v.wave == 1 ? 4 * abs(p - 0.5) - 1
                    : v.wave == 2 ? 2 * p - 1 : Double.random(in: -1...1)
                sum += w * env * v.vol
            }
            if i % 256 == 0 { voices.removeAll { Double($0.age) > $0.dur * rate } }
            out[i] = muted ? 0 : Float(max(-1, min(1, sum * 0.6)))
        }
        return out
    }
}

final class Player {
    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode?
    func start(_ synth: Synth) {
        if source == nil {
            guard let format = AVAudioFormat(standardFormatWithSampleRate: synth.rate, channels: 1) else { return }
            let node = AVAudioSourceNode(format: format) { _, _, frames, list -> OSStatus in
                let data = synth.render(Int(frames))
                for buffer in UnsafeMutableAudioBufferListPointer(list) {
                    guard let p = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                    for i in 0..<data.count { p[i] = data[i] }
                }
                return noErr
            }
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            source = node
        }
        try? engine.start()
    }
    func stop() { engine.stop() }
}

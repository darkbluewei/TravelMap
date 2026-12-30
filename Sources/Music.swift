import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

// 自定义背景音乐：独立于行程，回正重开也不打断
final class Music: ObservableObject {
    static let shared = Music()
    @Published var on = false
    @Published var name = ""
    @Published var volume = 0.6 { didSet { audio?.volume = Float(volume) } }
    private var audio: AVAudioPlayer?

    private init() {
        if let path = UserDefaults.standard.string(forKey: "mt_music") { load(URL(fileURLWithPath: path), play: false) }
    }
    private func load(_ url: URL, play: Bool) {
        guard let a = try? AVAudioPlayer(contentsOf: url) else { return }
        audio?.stop()
        audio = a
        a.numberOfLoops = -1
        a.volume = Float(volume)
        name = url.deletingPathExtension().lastPathComponent
        if play { a.play(); on = true }
    }
    func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        if panel.runModal() == .OK, let url = panel.url {
            UserDefaults.standard.set(url.path, forKey: "mt_music")
            load(url, play: true)
        }
    }
    func toggle() {
        guard let a = audio else { choose(); return }
        if a.isPlaying { a.pause() } else { a.play() }
        on = a.isPlaying
    }
}

struct MusicControl: View {
    @ObservedObject var music = Music.shared
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button(music.on ? "暂停我的音乐" : "播放我的音乐") { music.toggle() }
                Button("选择文件…") { music.choose() }
            }
            if !music.name.isEmpty {
                Text(music.name).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Slider(value: $music.volume, in: 0...1)
            }
        }
    }
}

// “回正”= 换一个全新的 Store，相当于重新打开软件（保留已填的行程）
final class Session: ObservableObject {
    @Published var store = Store()
    @Published var generation = 0
    func restart() {
        let old = store, fresh = Store()
        old.shutdown()
        fresh.rows = old.rows
        fresh.title = old.title
        store = fresh
        generation += 1
    }
}
extension Notification.Name { static let restartApp = Notification.Name("mt_restart") }

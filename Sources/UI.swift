import SwiftUI
import SceneKit

final class PlayClock: ObservableObject {
    @Published var t = 0.0
    @Published var duration = 1.0
}

// 支持鼠标操控的 3D 视图
final class MapSCNView: SCNView {
    weak var store: Store?
    override var acceptsFirstResponder: Bool { true }
    override func scrollWheel(with e: NSEvent) { store?.zoom(exp(-e.scrollingDeltaY * (e.hasPreciseScrollingDeltas ? 0.006 : 0.08))) }
    override func magnify(with e: NSEvent) { store?.zoom(1 / max(0.2, 1 + e.magnification)) }
    override func mouseDown(with e: NSEvent) { if e.clickCount == 2 { store?.resetCamera() } }
    override func mouseDragged(with e: NSEvent) {
        if e.modifierFlags.contains(.option) { store?.orbit(e.deltaX, e.deltaY) }
        else { store?.drag(e.deltaX, e.deltaY) }
    }
    override func rightMouseDragged(with e: NSEvent) { store?.orbit(e.deltaX, e.deltaY) }
}

struct MapContainer: NSViewRepresentable {
    let store: Store
    func makeNSView(context: Context) -> MapSCNView {
        let v = MapSCNView()
        v.store = store
        v.scene = store.scene
        v.pointOfView = store.camera
        v.antialiasingMode = .multisampling4X
        v.rendersContinuously = true
        v.preferredFramesPerSecond = 60
        return v
    }
    func updateNSView(_ v: MapSCNView, context: Context) {}
}

struct TransportBar: View {
    @ObservedObject var s: Store
    @ObservedObject var clock: PlayClock
    var body: some View {
        HStack(spacing: 12) {
            Button { s.seek(0) } label: { Image(systemName: "backward.end.fill") }
            Button { s.togglePause() } label: {
                Image(systemName: s.playing && !s.paused ? "pause.fill" : "play.fill").font(.title2).frame(width: 24)
            }
            Slider(value: Binding(get: { clock.t }, set: { s.seek($0) }), in: 0...max(1, clock.duration))
            Text(String(format: "%d:%02d", Int(clock.t) / 60, Int(clock.t) % 60)).monospacedDigit()
            Picker("", selection: $s.rate) {
                Text("0.5×").tag(0.5); Text("1×").tag(1.0); Text("2×").tag(2.0); Text("4×").tag(4.0)
            }.labelsHidden().frame(width: 70)
            Button { s.resetCamera() } label: { Image(systemName: "scope") }.help("镜头回到跟随（双击地图也可以）")
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 18).padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .shadow(radius: 10)
        .frame(maxWidth: 640)
        .disabled(s.recording)
    }
}

struct HUDView: View {
    @ObservedObject var s: Store
    var body: some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 6) {
                Text(s.route).font(.headline)
                Text(s.date).font(.system(size: 34, weight: .heavy, design: .rounded)).foregroundStyle(.orange)
                    .contentTransition(.numericText())
                Text(s.day).font(.caption).foregroundStyle(.secondary)
                ProgressView(value: min(1, max(0, s.progress))).tint(.orange).frame(width: 220)
            }
            .padding(16).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18)).shadow(radius: 8)
            if !s.stamp.isEmpty {
                Text(s.stamp).font(.system(size: 18, weight: .bold, design: .serif)).multilineTextAlignment(.center)
                    .foregroundStyle(.red).frame(width: 112, height: 112)
                    .overlay(Circle().stroke(Color.red, lineWidth: 3)).rotationEffect(.degrees(-12))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            if !s.info.isEmpty {
                Text(s.info).lineSpacing(7).padding(18).frame(maxWidth: 360, alignment: .leading)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18)).shadow(radius: 10)
                    .padding(.bottom, 64)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct RowView: View {
    @Binding var row: Row
    let index: Int
    private var matches: [String] {
        let q = row.c.trimmingCharacters(in: .whitespaces)
        if q.isEmpty || DB.cities[q] != nil { return [] }
        return Array(DB.cities.keys.filter { $0.contains(q) }.sorted().prefix(5))
    }
    private var date: Binding<Date> {
        Binding(get: { dayFormat.date(from: row.d) ?? Date() }, set: { row.d = dayFormat.string(from: $0) })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(index + 1)").font(.caption.bold()).foregroundStyle(.white)
                    .frame(width: 20, height: 20).background(Circle().fill(Color.orange))
                TextField("城市", text: $row.c).font(.headline)
                if index > 0 {
                    Picker("", selection: $row.m) {
                        Text("🚗").tag("car"); Text("🚆").tag("train"); Text("✈️").tag("plane")
                    }.pickerStyle(.segmented).labelsHidden().frame(width: 110)
                }
            }
            if !matches.isEmpty {
                HStack { ForEach(matches, id: \.self) { n in Button(n) { row.c = n }.controlSize(.small) } }
            }
            HStack {
                if row.d.isEmpty {
                    Button("途经点 · 设置日期") { row.d = dayFormat.string(from: Date()) }.controlSize(.small)
                } else {
                    DatePicker("", selection: date, displayedComponents: .date).labelsHidden()
                    if index > 0 { Button("改为途经") { row.d = "" }.controlSize(.small) }
                }
                Spacer()
                Picker("", selection: $row.s) {
                    Text("短停").tag("0.6"); Text("正常").tag("1"); Text("久留").tag("1.6")
                }.labelsHidden().frame(width: 76)
            }
            TextField("备注", text: $row.n).font(.callout)
        }
        .textFieldStyle(.roundedBorder)
        .padding(.vertical, 6)
    }
}

struct TripList: View {
    @ObservedObject var s: Store
    var body: some View {
        List {
            TextField("旅程名称", text: $s.title).textFieldStyle(.roundedBorder)
            ForEach($s.rows) { $row in
                RowView(row: $row, index: s.rows.firstIndex { $0.id == row.id } ?? 0)
                    .contextMenu { Button("删除此地点", role: .destructive) { s.rows.removeAll { $0.id == row.id } } }
            }
            .onMove { s.rows.move(fromOffsets: $0, toOffset: $1) }
            Button { s.rows.append(Row()) } label: { Label("添加地点", systemImage: "plus.circle.fill") }
            Menu("经典线路") {
                ForEach(0..<presets.count, id: \.self) { i in Button(presets[i].name) { s.usePreset(i) } }
            }
            Menu("已保存的行程") {
                ForEach(s.saved.keys.sorted(), id: \.self) { k in Button(k) { s.apply(s.saved[k]!) } }
            }
            Text("拖动可排序，右键可删除").font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct LookForm: View {
    @ObservedObject var s: Store
    var body: some View {
        Form {
            Section("场景") {
                Picker("地图风格", selection: $s.mapStyle) { Text("地形").tag(0); Text("水墨").tag(1); Text("卡通").tag(2) }
                Picker("季节", selection: $s.season) {
                    Text("自动").tag(0); Text("春").tag(4); Text("夏").tag(7); Text("秋").tag(10); Text("冬").tag(1)
                }
                Slider(value: $s.hour, in: 0...24) { Text("时间") }
                Picker("视角", selection: $s.view) { Text("默认").tag(0); Text("低角度").tag(1); Text("俯瞰").tag(2); Text("侧面").tag(3) }
            }
            Section("小人") {
                ColorPicker("发色", selection: $s.look.hair)
                ColorPicker("衣服", selection: $s.look.shirt)
                TextField("胸前文字", text: $s.look.chest)
                Picker("发型", selection: $s.look.style) { Text("戴帽子").tag(0); Text("短发").tag(1); Text("长发").tag(2) }
                Picker("宠物", selection: $s.look.pet) { Text("无").tag(0); Text("小狗").tag(1); Text("小猫").tag(2) }
            }
            Section("声音") {
                Picker("音乐", selection: $s.music) { Text("轻快流行").tag(0); Text("民谣").tag(1); Text("钢琴").tag(2); Text("中国风").tag(3) }
                Toggle("静音", isOn: $s.muted)
                Toggle("交通音效", isOn: $s.sfx)
            }
        }
        .formStyle(.grouped)
    }
}

struct WorksForm: View {
    @ObservedObject var s: Store
    var body: some View {
        Form {
            Section("视频") {
                Picker("画幅", selection: $s.aspect) { Text("默认").tag(0); Text("9:16").tag(1); Text("16:9").tag(2); Text("1:1").tag(3) }
                TextField("水印", text: $s.watermark)
                Button(s.recording ? "录制中…" : "录制视频") { s.record() }.disabled(s.recording)
            }
            Section("图片") {
                Button("添加照片") { s.addPhoto() }
                Button("旅行明信片") { s.export(.card) }
                Button("本站明信片") { s.export(.stop) }
                Button("旅行手账") { s.export(.journal) }
                Button("导出封面") { s.export(.cover) }
            }
            Section("分享") {
                TextField("分享码", text: $s.share)
                Button("生成分享码") { s.makeCode() }
                Button("导入分享码") { s.readCode() }
                Button("复制行程文字") { s.copyText() }
            }
            Section("费用") {
                Toggle("显示费用与用时", isOn: $s.showCost)
                Toggle("穷游模式", isOn: $s.budget)
                Toggle("到站信息卡片", isOn: $s.showCard)
                Text(s.stats).font(.callout).textSelection(.enabled)
            }
        }
        .formStyle(.grouped)
    }
}

struct ContentView: View {
    @ObservedObject var s: Store
    @State private var tab = 0

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                Picker("", selection: $tab) { Text("行程").tag(0); Text("画面").tag(1); Text("作品").tag(2) }
                    .pickerStyle(.segmented).labelsHidden().padding(10)
                if tab == 0 { TripList(s: s) } else if tab == 1 { LookForm(s: s) } else { WorksForm(s: s) }
                if !s.message.isEmpty { Text(s.message).font(.callout).foregroundStyle(.orange).padding(8) }
            }
            .navigationSplitViewColumnWidth(min: 330, ideal: 370, max: 460)
        } detail: {
            detail
        }
        .frame(minWidth: 1100, minHeight: 700)
        .navigationTitle(s.title.isEmpty ? "地图旅行动画" : s.title)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { s.play() } label: { Label("开始旅行", systemImage: "airplane.departure") }
                Button { s.record() } label: { Label("录制视频", systemImage: "record.circle") }
                Button { s.export(.card) } label: { Label("明信片", systemImage: "photo.on.rectangle") }
                Button { NSApp.keyWindow?.toggleFullScreen(nil) } label: { Label("全屏", systemImage: "arrow.up.left.and.arrow.down.right") }
            }
        }
    }

    private var detail: some View {
        ZStack(alignment: .bottom) {
            MapContainer(store: s)
            HUDView(s: s).allowsHitTesting(false)
            TransportBar(s: s, clock: s.clock).padding(.bottom, 16).padding(.horizontal, 20)
        }
    }
}

@main
struct TravelMapApp: App {
    @StateObject private var store = Store()
    var body: some Scene {
        WindowGroup { ContentView(s: store) }
            .defaultSize(width: 1440, height: 900)
            .commands {
                CommandGroup(replacing: .newItem) {
                    Button("打开行程…") { store.openFile() }.keyboardShortcut("o")
                    Button("保存行程到文件…") { store.saveFile() }.keyboardShortcut("s", modifiers: [.command, .shift])
                    Button("保存到应用内") { store.save() }.keyboardShortcut("s")
                }
                CommandMenu("旅行") {
                    Button("开始旅行") { store.play() }.keyboardShortcut(.return, modifiers: .command)
                    Button("暂停 / 继续") { store.togglePause() }.keyboardShortcut("p")
                    Button("镜头复位") { store.resetCamera() }.keyboardShortcut("0")
                    Button("录制视频…") { store.record() }.keyboardShortcut("e", modifiers: [.command, .shift])
                }
            }
    }
}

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
    override func scrollWheel(with e: NSEvent) {
        if e.hasPreciseScrollingDeltas && !e.modifierFlags.contains(.command) { store?.drag(e.scrollingDeltaX, e.scrollingDeltaY) }
        else { store?.zoom(exp(-e.scrollingDeltaY * (e.hasPreciseScrollingDeltas ? 0.006 : 0.08))) }
    }
    override func magnify(with e: NSEvent) { store?.zoom(1 / max(0.2, 1 + e.magnification)) }
    override func mouseDown(with e: NSEvent) { if e.clickCount == 2 { store?.followCamera() } }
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
        let overlay = LabelOverlay(frame: v.bounds)
        overlay.store = store
        overlay.autoresizingMask = [.width, .height]
        v.addSubview(overlay)
        return v
    }
    func updateNSView(_ v: MapSCNView, context: Context) {}
}

struct TransportBar: View {
    @ObservedObject var s: Store
    @ObservedObject var clock: PlayClock
    var body: some View {
        HStack(spacing: 14) {
            Button { s.seek(0) } label: { Image(systemName: "backward.end.fill") }
            Button { s.togglePause() } label: {
                Image(systemName: s.playing && !s.paused ? "pause.fill" : "play.fill")
                    .font(.title3).foregroundStyle(.white).frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.gradient))
            }
            VStack(spacing: 2) {
                Slider(value: Binding(get: { clock.t }, set: { s.seek($0) }), in: 0...max(1, clock.duration))
                GeometryReader { g in
                    ForEach(Array(s.stationTimes.enumerated()), id: \.offset) { item in
                        Circle().fill(clock.t >= item.element ? Theme.accent : Color.secondary.opacity(0.4))
                            .frame(width: 6, height: 6)
                            .position(x: 10 + (g.size.width - 20) * CGFloat(item.element / max(1, clock.duration)), y: 3)
                    }
                }
                .frame(height: 6)
            }
            Text(String(format: "%d:%02d", Int(clock.t) / 60, Int(clock.t) % 60))
                .font(.system(.callout, design: .rounded)).monospacedDigit().foregroundStyle(.secondary)
            Picker("", selection: $s.rate) {
                Text("0.5×").tag(0.5); Text("1×").tag(1.0); Text("2×").tag(2.0); Text("4×").tag(4.0)
            }.labelsHidden().frame(width: 70)
            Button { s.followCamera() } label: { Image(systemName: "scope") }.help("镜头回到跟随（双击地图也可以）")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16).padding(.vertical, 10)
        .glass(30)
        .frame(maxWidth: 680)
        .disabled(s.recording)
    }
}

struct MapControls: View {
    let s: Store
    private func button(_ symbol: String, _ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 17, weight: .semibold))
                Text(title).font(.system(size: 10, weight: .medium))
            }
            .frame(width: 46, height: 46).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
    var body: some View {
        VStack(spacing: 4) {
            button("location.north.circle.fill", "回正") { NotificationCenter.default.post(name: .restartApp, object: nil) }
            Divider().frame(width: 30)
            button("plus", "放大") { s.zoom(0.75) }
            button("minus", "缩小") { s.zoom(1.33) }
            Divider().frame(width: 30)
            button("view.3d", "俯视") { s.toggleTilt() }
        }
        .padding(6)
        .glass(18)
    }
}

struct HUDView: View {
    @ObservedObject var s: Store
    @Environment(\.exporting) private var exporting
    var body: some View {
        ZStack {
            header.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            if !s.stamp.isEmpty {
                Text(s.stamp).font(.system(size: 17, weight: .heavy, design: .serif)).multilineTextAlignment(.center)
                    .foregroundStyle(Theme.accent).frame(width: 108, height: 108)
                    .background(Circle().fill(.white.opacity(0.85)))
                    .overlay(Circle().strokeBorder(Theme.accent, lineWidth: 3).padding(5))
                    .rotationEffect(.degrees(-10)).shadow(radius: 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
            Group {
                if let t = s.summary { summaryCard(t) }
                else if let a = s.arrival, !s.info.isEmpty { arrivalCard(a) }
            }
            .padding(.bottom, exporting ? 0 : 76)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .transition(.move(edge: .trailing).combined(with: .opacity))
        }
        .padding(22)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: s.stamp)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(s.route).font(.system(size: 12, weight: .semibold)).tracking(1.5).foregroundStyle(.secondary)
            if s.date != "—" {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(s.date).font(.system(size: 40, weight: .semibold, design: .serif)).monospacedDigit()
                    .foregroundStyle(Theme.gradient).contentTransition(.numericText())
                Text(s.day).font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(.secondary)
            }
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.1)).frame(width: 240, height: 5)
                Capsule().fill(Theme.gradient).frame(width: 240 * CGFloat(min(1, max(0, s.progress))), height: 5)
            }
            }
        }
        .padding(.horizontal, 22).padding(.vertical, 18).glass(22)
    }

    private func line(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(Theme.accent).frame(width: 18)
            Text(text).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func arrivalCard(_ a: Arrival) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Capsule().fill(Theme.gradient).frame(width: 44, height: 5)
            Text("\(a.kind) · \(a.date)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(a.city).font(.system(size: 38, weight: .black, design: .serif))
            if !a.title.isEmpty {
                Text(a.title).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.accent)
                Divider()
                line("fork.knife", a.food)
                line("camera.fill", a.spots)
            }
            if !a.note.isEmpty { line("note.text", a.note) }
        }
        .padding(22).frame(width: 320, alignment: .leading).glass(24)
    }

    private func tile(_ value: Int, _ unit: String) -> some View {
        VStack {
            Text("\(value)").font(.system(size: 30, weight: .heavy, design: .rounded)).foregroundStyle(Theme.gradient)
            Text(unit).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func summaryCard(_ t: Summary) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("旅行总结").font(.system(size: 24, weight: .black, design: .serif))
            HStack { tile(t.days, "天"); tile(t.cities, "座城市"); tile(t.km, "公里") }
            ForEach(Array(t.modes.enumerated()), id: \.offset) { item in
                let m = item.element
                HStack {
                    Image(systemName: Theme.modeSymbol(m.0)).foregroundStyle(Theme.accent).frame(width: 20)
                    Spacer()
                    Text("\(m.1) 公里").monospacedDigit()
                }
            }
        }
        .padding(22).frame(width: 320).glass(24)
    }
}

struct RowView: View {
    @Binding var row: Row
    let index: Int
    let onDelete: () -> Void
    @State private var calendarShown = false
    private var matches: [String] {
        let q = row.c.trimmingCharacters(in: .whitespaces)
        if q.isEmpty || DB.cities[q] != nil { return [] }
        return Array(DB.cities.keys.filter { $0.contains(q) }.sorted().prefix(5))
    }
    private var date: Binding<Date> {
        Binding(get: { dayFormat.date(from: row.d) ?? Date() }, set: { row.d = dayFormat.string(from: $0) })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if index > 0 {
                Picker("", selection: $row.m) {
                    Label("自驾", systemImage: "car.fill").tag("car")
                    Label("火车", systemImage: "tram.fill").tag("train")
                    Label("飞机", systemImage: "airplane").tag("plane")
                }.pickerStyle(.segmented).labelsHidden().padding(.horizontal, 30)
            }
            card
        }
        .padding(.vertical, 4)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text("\(index + 1)").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(.white)
                    .frame(width: 24, height: 24).background(Circle().fill(Theme.gradient))
                TextField("输入城市", text: $row.c).textFieldStyle(.plain).font(.system(size: 19, weight: .bold))
                CityMenu(city: $row.c)
                Button(role: .destructive, action: onDelete) { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(.tertiary).help("删除此地点")
            }
            if !citySuggest(row.c).isEmpty {
                HStack(spacing: 6) { ForEach(citySuggest(row.c), id: \.self) { n in Button(n) { row.c = n }.controlSize(.small) } }
            }
            HStack {
                Button {
                    if row.d.isEmpty { row.d = dayFormat.string(from: Date()) }
                    calendarShown = true
                } label: {
                    Label(row.d.isEmpty ? "途经点" : row.d, systemImage: "calendar")
                }
                .popover(isPresented: $calendarShown, arrowEdge: .trailing) {
                    DatePicker("", selection: date, displayedComponents: .date)
                        .datePickerStyle(.graphical).labelsHidden()
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                        .scaleEffect(1.4).frame(width: 220, height: 230).padding()
                }
                if index > 0 && !row.d.isEmpty { Button("改为途经") { row.d = "" }.controlSize(.small) }
                Spacer()
                Picker("", selection: $row.s) {
                    Text("短停").tag("0.6"); Text("正常").tag("1"); Text("久留").tag("1.6")
                }.labelsHidden().frame(width: 76)
            }
            TextField("写点备注…", text: $row.n).textFieldStyle(.plain).font(.callout).foregroundStyle(.secondary)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.primary.opacity(0.07)))
        .shadow(color: .black.opacity(0.06), radius: 12, y: 5)
    }
}

struct TripList: View {
    @ObservedObject var s: Store
    var body: some View {
        VStack(spacing: 0) {
            List {
                TextField("给这段旅程起个名字", text: $s.title)
                    .textFieldStyle(.plain).font(.system(size: 22, weight: .heavy, design: .serif))
                    .listRowSeparator(.hidden)
                ForEach($s.rows) { $row in
                    RowView(row: $row, index: s.rows.firstIndex { $0.id == row.id } ?? 0,
                            onDelete: { s.rows.removeAll { $0.id == row.id } })
                        .listRowSeparator(.hidden)
                }
                .onMove { s.rows.move(fromOffsets: $0, toOffset: $1) }
                Button { s.rows.append(Row()) } label: {
                    Label("添加地点", systemImage: "plus").frame(maxWidth: .infinity).padding(.vertical, 8)
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5])))
                }
                .buttonStyle(.plain).foregroundStyle(Theme.accent).listRowSeparator(.hidden)
            }
            HStack {
                Menu("经典线路") {
                    ForEach(0..<presets.count, id: \.self) { i in Button(presets[i].name) { s.usePreset(i) } }
                }
                Menu("已保存") {
                    ForEach(s.saved.keys.sorted(), id: \.self) { k in Button(k) { s.apply(s.saved[k]!) } }
                }
                Button("保存") { s.save() }
            }
            .padding(.horizontal, 14).padding(.top, 8)
            Button { s.play() } label: {
                Label("开始旅行", systemImage: "paperplane.fill").font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.gradient))
            }
            .buttonStyle(.plain).padding(14)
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
                Toggle("电影运镜（随路程推拉）", isOn: $s.cinematic)
                MusicControl()
                Picker("视角", selection: $s.view) { Text("默认").tag(0); Text("低角度").tag(1); Text("俯瞰").tag(2); Text("侧面").tag(3) }
            }
            Section("图层") {
                Toggle("地名文字", isOn: $s.showNames)
                Toggle("树木", isOn: $s.showTrees)
                Toggle("到访热力图（绿1次、黄2次、橙3次、红4次以上）", isOn: $s.showHeat)
                Toggle("热门景点推荐", isOn: $s.showHot)
                Toggle("河流、山脉、云和卡通角色", isOn: $s.showScenery)
                Toggle("季节飘落（雪花、花瓣、落叶）", isOn: $s.showFalling)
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
                Button(s.recording ? "停止录制" : "录制视频") { s.record() }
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

struct MapShade: View {
    let style: Int
    var body: some View {
        ZStack {
            // 暗角：把视线收向画面中心
            RadialGradient(colors: [.clear, Color(red: 0.03, green: 0.07, blue: 0.13).opacity(0.16)],
                           center: .center, startRadius: 280, endRadius: 900)
            if style == 1 {
                Rectangle().strokeBorder(Color(red: 0.36, green: 0.27, blue: 0.18), lineWidth: 12)
            }
        }
    }
}

// 录制视频用的叠加层：只有用户自己填了水印才显示
struct ExportOverlay: View {
    let s: Store
    var body: some View {
        ZStack {
            MapShade(style: s.mapStyle)
            HUDView(s: s)
            if !s.watermark.isEmpty {
                Text(s.watermark).font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 14).padding(.vertical, 8).glass(16)
                    .padding(22)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
        }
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
        .sheet(isPresented: Binding(get: { s.preview != nil }, set: { if !$0 { s.preview = nil } })) {
            VStack(spacing: 12) {
                if let image = s.preview {
                    Image(nsImage: image).resizable().scaledToFit().frame(maxWidth: 760, maxHeight: 620)
                }
                HStack {
                    Button("关闭") { s.preview = nil }.keyboardShortcut(.cancelAction)
                    Button("保存图片…") { s.savePreview() }.keyboardShortcut(.defaultAction)
                }
            }
            .padding(20)
        }
        .tint(Theme.accent)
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
            MapShade(style: s.mapStyle).allowsHitTesting(false)
            HUDView(s: s).allowsHitTesting(false)
            MapControls(s: s).padding(.trailing, 18).padding(.top, 150)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            TransportBar(s: s, clock: s.clock).padding(.bottom, 16).padding(.horizontal, 20)
        }
    }
}

@main
struct TravelMapApp: App {
    @StateObject private var session = Session()
    private var store: Store { session.store }
    var body: some Scene {
        WindowGroup {
            ContentView(s: session.store).id(session.generation)
                .onReceive(NotificationCenter.default.publisher(for: .restartApp)) { _ in session.restart() }
        }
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
                    Button("镜头复位") { NotificationCenter.default.post(name: .restartApp, object: nil) }.keyboardShortcut("0")
                    Button("录制视频…") { store.record() }.keyboardShortcut("e", modifiers: [.command, .shift])
                }
            }
    }
}

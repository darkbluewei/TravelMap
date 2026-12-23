import SwiftUI
import SceneKit
import UniformTypeIdentifiers

struct Leg { let path: [SCNVector3]; let mode: String; let km: Double; let from, to: Int; let walk: Double }

final class Store: ObservableObject {
    @Published var title = ""
    @Published var rows = [Row(c: "北京", d: "2026-10-01"), Row(c: "天津", d: "2026-10-03"),
                           Row(c: "南宁", d: "2026-10-08", m: "plane")]
    @Published var message = ""
    @Published var route = "输入行程后点“开始旅行”"
    @Published var date = "—"
    @Published var day = ""
    @Published var progress = 0.0
    @Published var info = ""
    @Published var showCard = true
    @Published var share = ""
    @Published var stats = ""
    @Published var showCost = false
    @Published var budget = false
    @Published var view = 0
    @Published var mapStyle = 0 { didSet { terrain.geometry?.firstMaterial?.diffuse.contents = mapTexture(mapStyle) } }
    @Published var season = 0 { didSet { applySeason() } }
    @Published var look = Look() { didSet { dress() } }
    private var photo: NSImage?
    private let terrain = terrainNode()
    @Published var music = 0 { didSet { synth.style = music } }
    @Published var muted = false { didSet { synth.muted = muted } }
    @Published var sfx = true { didSet { synth.sfxOn = sfx } }
    @Published var aspect = 0
    @Published var watermark = ""
    @Published var recording = false
    let synth = Synth()
    private let player = Player()
    private var recorder: Recorder?
    private var lastArrived = -1
    private var finished = false
    private var tail = 0
    @Published var saved: [String: Trip] = [:]

    let scene = SCNScene()
    let camera = SCNNode()
    private let routes = SCNNode()
    private let avatar = SCNNode()
    private var figure = Figure(Look())
    private var focus = SCNVector3(0, 0, 0)
    private var zoom: CGFloat = 45
    private var stops: [Stop] = []
    private var legs: [Leg] = []
    private var time = 0.0
    private var timer: Timer?

    init() {
        scene.background.contents = NSColor(red: 0.87, green: 0.94, blue: 0.92, alpha: 1)
        scene.rootNode.addChildNode(terrain)
        avatar.addChildNode(figure.root); avatar.isHidden = true
        let sun = SCNNode(); sun.light = SCNLight(); sun.light?.type = .directional
        sun.light?.castsShadow = true; sun.light?.shadowRadius = 4
        sun.light?.shadowMapSize = CGSize(width: 2048, height: 2048)
        sun.light?.shadowColor = NSColor.black.withAlphaComponent(0.35)
        sun.eulerAngles = SCNVector3(-0.9, 0.5, 0)
        let amb = SCNNode(); amb.light = SCNLight(); amb.light?.type = .ambient; amb.light?.intensity = 450
        camera.camera = SCNCamera(); camera.camera?.zFar = 500
        for n in [routes, avatar, sun, amb, camera] { scene.rootNode.addChildNode(n) }
        look(focus, 45)
        if let d = UserDefaults.standard.data(forKey: "mt_trips"),
           let t = try? JSONDecoder().decode([String: Trip].self, from: d) { saved = t }
    }

    private func look(_ p: SCNVector3, _ dist: CGFloat) {
        // 默认 / 低角度跟随 / 高空俯瞰 / 侧面远景
        let v: (CGFloat, CGFloat) = [(1, 1), (0.45, 0.55), (1.9, 0.8), (0.35, 1.6)][view]
        camera.position = SCNVector3(p.x, p.y + dist * 0.85 * v.0, p.z + dist * 0.6 * v.1)
        camera.look(at: p)
    }

    func play() {
        if recording { return }
        let r = parseStops(rows)
        if let e = r.error { message = e; return }
        for k in 1..<r.stops.count where region(r.stops[k].city) != region(r.stops[k - 1].city) && r.stops[k].mode != "plane" {
            message = "跨洲或跨海的路段只能选飞机"; return
        }
        message = ""; stats = ""; stops = r.stops; legs = []; time = 0
        routes.childNodes.forEach { $0.removeFromParentNode() }
        for k in 1..<stops.count {
            let s = stops[k]
            let names = [stops[k - 1].city] + s.via + [s.city]
            var path: [SCNVector3] = []
            var km = 0.0
            for j in 1..<names.count {
                let chain = s.mode == "plane" ? [names[j - 1], names[j]] : Router.route(names[j - 1], names[j], s.mode)
                for i in 1..<chain.count {
                    let a = DB.cities[chain[i - 1]]!, b = DB.cities[chain[i]]!
                    let d = DB.km(chain[i - 1], chain[i])
                    km += d * (s.mode == "plane" ? 1 : 1.12)
                    for q in 0...30 {
                        let t = Double(q) / 30
                        var lng = a.lng + (b.lng - a.lng) * t, lat = a.lat + (b.lat - a.lat) * t
                        var lift = 0.12
                        if s.mode == "plane" {
                            // 与网页版一样：航线向一侧弯出 14%，并抬高
                            lng += -(b.lat - a.lat) * 0.14 * sin(t * .pi)
                            lat += (b.lng - a.lng) * 0.14 * sin(t * .pi)
                            lift += pow(max(0, sin(t * .pi)), 0.7) * min(3.5, 1 + d / 900)
                        }
                        path.append(point(lng, lat, lift: lift))
                    }
                }
            }
            let days = s.date.timeIntervalSince(stops[k - 1].date) / 86400
            legs.append(Leg(path: path, mode: s.mode, km: km, from: k - 1, to: k, walk: min(9, 4 + days * 0.5)))
            let color: NSColor = s.mode == "plane" ? rgb(229, 72, 77) : s.mode == "car" ? rgb(255, 122, 69) : rgb(40, 100, 210)
            for i in 1..<path.count where s.mode != "plane" || i % 3 != 0 {
                if let seg = tube(path[i - 1], path[i], 0.045, color) { routes.addChildNode(seg) }
            }
        }
        for s in stops {
            let c = DB.cities[s.city]!
            let pin = landmark(DB.types[s.city] ?? "pin"); pin.position = point(c.lng, c.lat)
            let l = label(s.city); l.position = point(c.lng, c.lat, lift: 1.3)
            routes.addChildNode(pin); routes.addChildNode(l)
        }
        for s in stops {
            for name in s.via {
                let c = DB.cities[name]!
                let m = ball(0.09, .systemOrange); m.position = point(c.lng, c.lat, lift: 0.2)
                let l = label(name); l.position = point(c.lng, c.lat, lift: 0.5)
                routes.addChildNode(m); routes.addChildNode(l)
            }
        }
        makeStats()
        avatar.isHidden = false
        applySeason()
        synth.reset(); lastArrived = -1; finished = false
        player.start(synth)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.tick(1.0 / 60) }
    }

    private func tick(_ dt: Double) {
        if finished { return }
        time += dt
        var t = time
        for leg in legs {
            let dwell = 1.8 * stops[leg.from].stay
            if t < dwell { arrive(leg.from, at: leg.path[0]); return }
            t -= dwell
            if t < leg.walk {
                let w = t / leg.walk
                let e = 0.4 * w + 0.6 * w * w * (3 - 2 * w)
                let f = e * Double(leg.path.count - 1)
                let i = min(Int(f), leg.path.count - 2)
                let a = leg.path[i], b = leg.path[i + 1], u = CGFloat(f - Double(i))
                let p = SCNVector3(a.x + (b.x - a.x) * u, a.y + (b.y - a.y) * u, a.z + (b.z - a.z) * u)
                avatar.position = p
                avatar.eulerAngles.y = atan2(b.x - a.x, b.z - a.z)
                figure.show(leg.mode, phase: time * 9)
                synth.mood = 1; synth.ride = leg.mode
                synth.bpm = leg.mode == "car" ? 100 : leg.mode == "train" ? 112 : 124
                follow(p, CGFloat(min(18, max(6, leg.km / 110))))
                let from = stops[leg.from], to = stops[leg.to]
                let icon = leg.mode == "plane" ? "✈️" : leg.mode == "car" ? "🚗" : "🚆"
                route = "\(from.city) \(icon) \(to.city)"
                show(Date(timeInterval: to.date.timeIntervalSince(from.date) * e, since: from.date))
                info = ""
                return
            }
            t -= leg.walk
        }
        let last = stops.count - 1
        if t < 1.8 * stops[last].stay { arrive(last, at: legs[legs.count - 1].path.last!); return }
        finished = true; synth.mood = 3
        if !recording { timer?.invalidate() }
        overview()
    }

    private func follow(_ p: SCNVector3, _ d: CGFloat) {
        focus.x += (p.x - focus.x) * 0.08
        focus.y += (p.y - focus.y) * 0.08
        focus.z += (p.z - focus.z) * 0.08
        zoom += (d - zoom) * 0.04
        avatar.scale = SCNVector3(zoom / 9, zoom / 9, zoom / 9)
        look(focus, zoom)
    }

    private func arrive(_ k: Int, at p: SCNVector3) {
        let s = stops[k]
        synth.mood = 2; synth.ride = nil
        if lastArrived != k { lastArrived = k; if k > 0 { synth.chime() } }
        avatar.position = p
        avatar.eulerAngles.y = 0
        figure.show(nil, phase: 0)
        follow(p, 6)
        route = "到达 \(s.city)"
        show(s.date)
        var lines: [String] = []
        if showCard, let c = DB.cards[s.city] { lines = [s.city + " · " + c.title, "美食：" + c.food, "景点：" + c.spots] }
        if !s.note.isEmpty { lines.append("备注：" + s.note) }
        info = lines.joined(separator: "\n")
    }

    private func overview() {
        let c = stops.map { DB.cities[$0.city]! }
        let lng = c.map { $0.lng }, lat = c.map { $0.lat }
        let span = max(lng.max()! - lng.min()!, (lat.max()! - lat.min()!) * 1.6)
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 1.8
        defer { SCNTransaction.commit() }
        look(point((lng.max()! + lng.min()!) / 2, (lat.max()! + lat.min()!) / 2), CGFloat(max(18, span * 1.1)))
        let km = Int(legs.reduce(0) { $0 + $1.km })
        route = "旅程结束 · \(stops.count) 站 · 约 \(km) 公里"
        info = ""; progress = 1
    }

    private func show(_ d: Date) {
        date = dayFormat.string(from: d)
        let first = stops[0].date, total = stops[stops.count - 1].date.timeIntervalSince(first)
        day = "第 \(Int(d.timeIntervalSince(first) / 86400) + 1) 天"
        progress = total > 0 ? d.timeIntervalSince(first) / total : 0
    }

    private func makeStats() {
        if !showCost { return }
        if stops.contains(where: { abroad.contains($0.city) }) { return }
        var lines: [String] = []
        var km = 0.0, cost = 0.0, hours = 0.0, saving = 0.0
        for leg in legs {
            let e = estimate(leg.mode, leg.km, budget)
            let cheapest = ["car", "train", "plane"].map { estimate($0, leg.km, budget).c }.min()!
            km += leg.km; cost += e.c; hours += e.h; saving += max(0, e.c - cheapest)
            lines.append("\(modeIcon[leg.mode] ?? "") \(stops[leg.from].city)→\(stops[leg.to].city)  \(Int(leg.km.rounded())) km · \(hoursText(e.h)) · ¥\(Int(e.c.rounded()))")
        }
        let days = Int((stops[stops.count - 1].date.timeIntervalSince(stops[0].date) / 86400).rounded()) + 1
        lines.append("合计 · \(days) 天  \(Int(km.rounded())) km · \(hoursText(hours)) · ¥\(Int(cost.rounded()))")
        lines.append(saving > 20 ? "💡 穷游提示：每段都选最省的交通方式，可省约 ¥\(Int(saving.rounded()))（会多花些时间）。" : "✅ 当前搭配已经接近最省方案。")
        if budget { lines.append("（穷游模式：绿皮火车、国道自驾、特价机票）") }
        lines.append("里程按城市间路线估算，费用为参考价，不是实时票价。")
        stats = lines.joined(separator: "\n")
    }

    func usePreset(_ i: Int) {
        let p = presets[i]
        title = p.name
        rows = p.stops.components(separatedBy: ",").map { item in
            let a = item.components(separatedBy: " ")
            return Row(c: a[0], d: "2026-" + a[1], m: p.mode)
        }
        message = "已填入「\(p.name)」，点“开始旅行”看看"
    }

    func copyText() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(itinerary(Trip(t: title, r: rows)), forType: .string)
        message = "行程文字已复制"
    }

    private func dress() {
        figure.root.removeFromParentNode()
        figure = Figure(look)
        avatar.addChildNode(figure.root)
    }

    private func applySeason() {
        var month = season
        if month == 0 { month = stops.first.map { Calendar.current.component(.month, from: $0.date) } ?? 7 }
        let q = month == 12 || month < 3 ? 0 : month < 6 ? 1 : month < 9 ? 2 : 3
        let tint = [rgb(225, 236, 248), rgb(235, 255, 225), rgb(255, 255, 255), rgb(255, 222, 180)][q]
        terrain.geometry?.firstMaterial?.multiply.contents = tint
        scene.background.contents = [rgb(233, 241, 245), rgb(232, 243, 234), rgb(227, 240, 234), rgb(244, 236, 220)][q]
    }

    func addPhoto() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        if panel.runModal() == .OK, let url = panel.url, let image = NSImage(contentsOf: url) {
            photo = image; message = "照片已添加，下次生成明信片会带上它"
        }
    }

    func export(_ kind: PostKind) {
        if stops.count < 2 { message = "请先点“开始旅行”，播放结束后（看到全图）生成效果最好"; return }
        let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        renderer.scene = scene; renderer.pointOfView = camera
        let map = renderer.snapshot(atTime: 0, with: CGSize(width: 1400, height: 1440), antialiasingMode: .multisampling4X)
        let image = makePage(kind, title: title, stops: stops, km: legs.reduce(0) { $0 + $1.km },
                             current: min(max(0, lastArrived), stops.count - 1), map: map, photo: photo)
        if savePNG(image, kind.rawValue) { message = "已保存" + kind.rawValue }
    }

    func record() {
        if recording { return }
        if let e = parseStops(rows).error { message = e; return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = (title.isEmpty ? "旅行动画" : title) + ".mp4"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        play()
        if !message.isEmpty { return }
        timer?.invalidate(); player.stop()
        let sizes = [CGSize(width: 1280, height: 800), CGSize(width: 720, height: 1280),
                     CGSize(width: 1280, height: 720), CGSize(width: 960, height: 960)]
        do { recorder = try Recorder(url: url, size: sizes[aspect], scene: scene, camera: camera) }
        catch { message = "无法录制：\(error.localizedDescription)"; return }
        recording = true; tail = 0; message = "正在录制，请稍候…"
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 120, repeats: true) { [weak self] _ in self?.recordFrame() }
    }

    private func recordFrame() {
        guard let r = recorder else { return }
        if r.failed { timer?.invalidate(); recording = false; message = "录制失败"; return }
        if !r.ready { return }
        tick(1.0 / Double(Recorder.fps))
        if finished { tail += 1 }
        r.append(samples: synth.render(44100 / Recorder.fps), header: "\(route)\n\(date)  \(day)", info: info,
                 mark: watermark.isEmpty ? "地图旅行动画 3D" : watermark)
        if tail >= 3 * Recorder.fps {
            timer?.invalidate(); recorder = nil
            r.finish { [weak self] ok in
                self?.recording = false
                self?.message = ok ? "视频已保存" : "录制失败"
            }
        }
    }

    func save() {
        let name = title.isEmpty ? "行程\(saved.count + 1)" : title
        saved[name] = Trip(t: title, r: rows)
        UserDefaults.standard.set(try? JSONEncoder().encode(saved), forKey: "mt_trips")
        message = "已保存“\(name)”（同名会覆盖）"
    }
    func apply(_ t: Trip) {
        if t.r.count < 2 { message = "行程无效"; return }
        title = t.t; rows = t.r; message = "已载入行程"
    }
    func makeCode() {
        share = (try? JSONEncoder().encode(Trip(t: title, r: rows)))?.base64EncodedString() ?? ""
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(share, forType: .string)
        message = "分享码已生成并复制"
    }
    func readCode() {
        guard let d = Data(base64Encoded: share.trimmingCharacters(in: .whitespacesAndNewlines)),
              let t = try? JSONDecoder().decode(Trip.self, from: d) else { message = "分享码无法识别"; return }
        apply(t)
    }
    func move(_ i: Int, _ by: Int) {
        if rows.indices.contains(i + by) { rows.swapAt(i, i + by) }
    }
}

struct RowView: View {
    @Binding var row: Row
    let i: Int
    let move: (Int) -> Void
    var body: some View {
                    VStack {
                        HStack {
                            Text("\(i + 1)")
                            Picker("", selection: $row.m) {
                                Text("🚗 自驾").tag("car"); Text("🚆 火车").tag("train"); Text("✈️ 飞机").tag("plane")
                            }.labelsHidden().frame(width: 90).opacity(i == 0 ? 0 : 1)
                            TextField("城市", text: $row.c)
                            TextField("日期（留空=途经）", text: $row.d).frame(width: 120)
                        }
                        HStack {
                            Picker("", selection: $row.s) {
                                Text("短停").tag("0.6"); Text("正常").tag("1"); Text("久留").tag("1.6")
                            }.labelsHidden().frame(width: 80)
                            TextField("备注", text: $row.n)
                            Button("↑") { move(-1) }
                            Button("↓") { move(1) }
                        }
                    }
    }
}

struct ExtrasView: View {
    @ObservedObject var s: Store
    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Menu("✨ 经典线路") {
                    ForEach(0..<presets.count, id: \.self) { i in Button(presets[i].name) { s.usePreset(i) } }
                }
                Button("📝 复制行程文字") { s.copyText() }
            }
            Picker("音乐", selection: $s.music) {
                Text("轻快流行").tag(0); Text("民谣").tag(1); Text("钢琴").tag(2); Text("中国风").tag(3)
            }
            HStack { Toggle("静音", isOn: $s.muted); Toggle("交通音效", isOn: $s.sfx) }
            Picker("视频画幅", selection: $s.aspect) {
                Text("默认").tag(0); Text("竖屏 9:16").tag(1); Text("横屏 16:9").tag(2); Text("方形 1:1").tag(3)
            }
            TextField("水印（默认：地图旅行动画 3D）", text: $s.watermark)
            Button(s.recording ? "录制中…" : "🎬 录制视频") { s.record() }.disabled(s.recording)
            Picker("视角", selection: $s.view) {
                Text("默认").tag(0); Text("低角度跟随").tag(1); Text("高空俯瞰").tag(2); Text("侧面远景").tag(3)
            }
            Toggle("显示费用与用时", isOn: $s.showCost)
            if s.showCost { Toggle("穷游模式（绿皮火车、国道自驾、特价机票）", isOn: $s.budget) }
            Text(s.stats).font(.callout).textSelection(.enabled)
        }
    }
}

struct ContentView: View {
    @StateObject var s = Store()

    var body: some View {
        HSplitView {
            panel.frame(minWidth: 380, idealWidth: 420, maxWidth: 500)
            map.frame(minWidth: 600, maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 1000, minHeight: 650)
    }

    var map: some View {
        ZStack(alignment: .topLeading) {
            SceneView(scene: s.scene, pointOfView: s.camera, options: [.rendersContinuously], antialiasingMode: .multisampling4X)
            VStack(alignment: .leading) {
                Text(s.route)
                Text(s.date).font(.title.bold()).foregroundColor(.orange)
                Text(s.day).font(.caption)
                ProgressView(value: min(1, max(0, s.progress))).frame(width: 180)
            }
            .padding(10).background(.regularMaterial).cornerRadius(12).padding()
            if !s.info.isEmpty {
                Text(s.info).padding().background(.regularMaterial).cornerRadius(12)
                    .padding().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
        }
    }

    var panel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                TextField("旅程名称（可不填）", text: $s.title)
                ForEach($s.rows) { $row in
                    let i = s.rows.firstIndex { $0.id == row.id } ?? 0
                    RowView(row: $row, i: i, move: { s.move(i, $0) })
                    Divider()
                }
                Toggle("每站显示信息卡片", isOn: $s.showCard)
                HStack {
                    Button("＋ 添加地点") { s.rows.append(Row()) }
                    Button("－ 删除最后一个") { if s.rows.count > 2 { s.rows.removeLast() } }
                    Button("▶ 开始旅行") { s.play() }.buttonStyle(.borderedProminent)
                }
                HStack {
                    Button("💾 保存行程") { s.save() }
                    Menu("📂 已保存的行程") {
                        ForEach(s.saved.keys.sorted(), id: \.self) { k in Button(k) { s.apply(s.saved[k]!) } }
                    }
                }
                TextField("分享码", text: $s.share)
                HStack {
                    Button("📋 生成分享码") { s.makeCode() }
                    Button("📥 导入分享码") { s.readCode() }
                }
                ExtrasView(s: s)
                LookView(s: s)
                Text(s.message).foregroundColor(.red)
            }
            .textFieldStyle(.roundedBorder)
            .padding()
        }
    }
}

@main
struct TravelMapApp: App {
    var body: some Scene { WindowGroup("地图旅行动画 3D") { ContentView() } }
}

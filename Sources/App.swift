import SwiftUI
import SceneKit
import UniformTypeIdentifiers

struct Leg { let path: [SCNVector3]; let cum: [CGFloat]; let mode: String; let km: Double; let from, to: Int; let walk: Double }

final class Store: ObservableObject {
    @Published var title = ""
    @Published var rows: [Row] = [Row(c: "北京", d: "2026-10-01"), Row(c: "天津", d: "2026-10-03"),
                           Row(c: "南宁", d: "2026-10-08", m: "plane")] {
        didSet { if !playing { current = nil; applySeason() } }
    }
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
    @Published var cinematic = true
    // 沿最短方向缓缓转向目标方位角
    private func swing(to angle: CGFloat, _ rate: CGFloat = 0.45) -> CGFloat {
        cineYaw + atan2(sin(angle - cineYaw), cos(angle - cineYaw)) * rate
    }
    @Published var mapStyle = 0 { didSet { applySeason() } }
    @Published var season = 0 { didSet { applySeason() } }
    @Published var look = Look() { didSet { dress() } }
    private var photo: NSImage?
    private let terrain = terrainNode()
    private let world = worldNode(), scenery = sceneryNode()
    private let ambience = ambienceNode()
    private let toys = cartoonNode()
    private let hot = hotspotNode()
    private let wall = greatWallNode()
    @Published var showHot = false { didSet { hot.isHidden = !showHot } }
    private let heat = SCNNode()
    private var heatKey = ""
    @Published var showHeat = true { didSet { heat.isHidden = !showHeat } }
    private var cineYaw: CGFloat = 0, cineTarget: CGFloat = 0
    var labels = baseLabels
    var labelVersion = 0
    @Published var showNames = true { didSet { refreshLabels() } }
    @Published var showTrees = true { didSet { forest.root.isHidden = !showTrees } }
    @Published var showScenery = true { didSet { scenery.isHidden = !showScenery; ambience.isHidden = !showScenery; toys.isHidden = !showScenery; wall.isHidden = !showScenery } }
    private var current: Date?
    private var shownQuarter = -1
    @Published var showFalling = true { didSet { applySeason() } }
    @Published var preview: NSImage?
    var previewName = ""
    @Published var music = 0 { didSet { synth.style = music } }
    @Published var muted = false { didSet { synth.muted = muted } }
    @Published var sfx = true { didSet { synth.sfxOn = sfx } }
    @Published var aspect = 0
    @Published var watermark = ""
    @Published var recording = false
    let synth = Synth()
    private let player = Player()
    func shutdown() { timer?.invalidate(); playing = false; player.stop() }
    // 不管停留几天，都按一天的时长播放
    private func dwellTime(_ k: Int) -> Double { (k == 0 ? 3.6 : 3.2) * stops[k].stay }
    private var recorder: Recorder?
    private var lastArrived = -1
    private var finished = false
    private var tail = 0
    @Published var saved: [String: Trip] = [:]

    let scene = SCNScene()
    let camera = SCNNode()
    private let routes = SCNNode()
    private let avatar = SCNNode()
    private let blob = contactShadow()
    private var rideMode: String?
    private var hopY: CGFloat = 0
    private var figure = Figure(Look())
    private var focus = SCNVector3(0, 0, 0)
    private var heading: CGFloat = 0
    private var trails: [[SCNNode]] = []
    private var marks: [SCNNode] = []
    private var arrivedAt = 0.0
    private let forest = Forest()
    private let effects = Effects()
    @Published var ticks: [Double] = []
    @Published var stamp = ""
    @Published var arrival: Arrival?
    @Published var summary: Summary?
    @Published var stationTimes: [Double] = []
    @Published var paused = false
    @Published var rate = 1.0
    @Published var hour = 15.5 { didSet { applyLight() } }
    let clock = PlayClock()
    private let sunNode = SCNNode(), ambNode = SCNNode()
    private var camH: CGFloat = 32, camB: CGFloat = 27
    private var userZoom: CGFloat = 1, userYaw: CGFloat = 0, userPitch: CGFloat = 0
    private var pan = CGPoint.zero
    @Published var playing = false
    private var stops: [Stop] = []
    private var legs: [Leg] = []
    private var time = 0.0
    private var timer: Timer?

    init() {
        scene.background.contents = NSColor(red: 0.87, green: 0.94, blue: 0.92, alpha: 1)
        scene.rootNode.addChildNode(terrain)
        avatar.addChildNode(figure.root); avatar.addChildNode(blob); avatar.addChildNode(heroBeacon()); avatar.isHidden = true
        let sun = sunNode, amb = ambNode
        sun.light = SCNLight(); sun.light?.type = .directional
        amb.light = SCNLight(); amb.light?.type = .ambient
        sun.light?.castsShadow = true
        sun.light?.shadowMode = .forward
        sun.light?.shadowMapSize = CGSize(width: 4096, height: 4096)
        sun.light?.shadowSampleCount = 16
        sun.light?.shadowRadius = 4
        sun.light?.shadowBias = 6
        sun.light?.maximumShadowDistance = 60
        sun.light?.shadowColor = NSColor.black.withAlphaComponent(0.3)
        camera.camera = SCNCamera(); camera.camera?.zFar = 500
        for n in [routes, avatar, sun, amb, camera] { scene.rootNode.addChildNode(n) }
        camera.camera?.fieldOfView = 48
        focus = SCNVector3(-1, 0, 0)
        applyCamera()
        for n in [world, scenery, forest.root, effects.root, ambience, toys, hot, wall, heat] { scene.rootNode.addChildNode(n) }
        terrain.renderingOrder = 10
        terrain.castsShadow = false
        world.castsShadow = false
        // 专门接收阴影的透明地表
        if let ground = terrain.geometry?.copy() as? SCNGeometry {
            let m = SCNMaterial()
            m.lightingModel = .shadowOnly
            m.writesToDepthBuffer = false
            ground.materials = [m]
            let catcher = SCNNode(geometry: ground)
            catcher.position.y = 0.006
            catcher.renderingOrder = 11
            catcher.castsShadow = false
            scene.rootNode.addChildNode(catcher)
        }
        scene.fogStartDistance = 100; scene.fogEndDistance = 320
        applyLight()
        applySeason()
        if let d = UserDefaults.standard.data(forKey: "mt_trips"),
           let t = try? JSONDecoder().decode([String: Trip].self, from: d) { saved = t }
    }

    func play() {
        holdView = false;
        if recording { cancelRecording() }
        let r = parseStops(rows)
        if let e = r.error { message = e; return }
        for k in 1..<r.stops.count where region(r.stops[k].city) != region(r.stops[k - 1].city) && r.stops[k].mode != "plane" {
            message = "跨洲或跨海的路段只能选飞机"; return
        }
        message = ""; stats = ""; stops = r.stops; legs = []; time = 0; heading = 0
        routes.childNodes.forEach { $0.removeFromParentNode() }
        trails = []; marks = []
        let colors = [0xe8453c, 0x2f6fed, 0x8e44ec, 0x0e9f6e, 0xe91e8c, 0xf28c00]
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
                    for q in (path.isEmpty ? 0 : 1)...96 {
                        let t = Double(q) / 96
                        var lng = a.lng + (b.lng - a.lng) * t, lat = a.lat + (b.lat - a.lat) * t
                        var lift = s.mode == "plane" ? 0.2 : 0.07
                        if s.mode == "plane" {
                            lng += -(b.lat - a.lat) * 0.14 * sin(t * .pi)
                            lat += (b.lng - a.lng) * 0.14 * sin(t * .pi)
                            lift += pow(max(0, sin(t * .pi)), 0.7) * min(3.5, 1 + d / 900)
                        }
                        path.append(point(lng, lat, lift: lift))
                    }
                }
            }
            var cum: [CGFloat] = [0]
            for i in 1..<path.count {
                let dx = path[i].x - path[i - 1].x, dy = path[i].y - path[i - 1].y, dz = path[i].z - path[i - 1].z
                cum.append(cum[i - 1] + sqrt(dx * dx + dy * dy + dz * dz))
            }
            let len = Double(cum.last!)
            let speed: Double = s.mode == "car" ? 4 : s.mode == "train" ? 6 : 9
            legs.append(Leg(path: path, cum: cum, mode: s.mode, km: km, from: k - 1, to: k, walk: max(3, min(10, len / speed))))
            var trail: [SCNNode] = []
            let width: CGFloat = 0.07 * CGFloat(max(0.3, min(1, len / 3)))
            for i in 1..<path.count {
                if let seg = tube(path[i - 1], path[i], width, hex(colors[(k - 1) % 6])) {
                    seg.geometry?.firstMaterial?.lightingModel = .constant
                    seg.geometry?.firstMaterial?.emission.contents = NSColor.black
                    seg.renderingOrder = 17
                    let group = SCNNode()
                    group.addChildNode(seg)
                    if let edge = tube(path[i - 1], path[i], width * 1.45, hex(colors[(k - 1) % 6]).blended(withFraction: 0.45, of: .black) ?? .black) {
                        edge.geometry?.firstMaterial?.lightingModel = .constant
                        edge.renderingOrder = 16
                        edge.position.y -= width * 1.1
                        group.addChildNode(edge)
                    }
                    group.isHidden = true; routes.addChildNode(group)
                }
                trail.append(routes.childNodes.last ?? SCNNode())
            }
            trails.append(trail)
        }
        for s in stops {
            let c = DB.cities[s.city]!
            let mark = SCNNode(); mark.position = point(c.lng, c.lat)
            let base = SCNCylinder(radius: 0.46, height: 0.12)
            base.firstMaterial?.diffuse.contents = NSColor.white
            var away = CGPoint.zero
            for other in stops where other.city != s.city {
                let q = DB.cities[other.city]!
                let dx = (c.lng - q.lng) * 0.85, dz = q.lat - c.lat
                let d2 = max(0.3, dx * dx + dz * dz)
                away.x += CGFloat(dx / d2); away.y += CGFloat(dz / d2)
            }
            let len = max(0.0001, hypot(away.x, away.y))
            let offset = SCNVector3(away.x / len * 1.0, 0, away.y / len * 1.0)
            base.firstMaterial?.diffuse.contents = NSColor(red: 0.62, green: 0.74, blue: 0.5, alpha: 1)
            let plinth = SCNNode(geometry: base)
            plinth.position = offset
            mark.addChildNode(plinth)
            let model = landmark(DB.types[s.city] ?? "pin")
            model.position = SCNVector3(offset.x, 0.03, offset.z)
            mark.addChildNode(model)
            mark.scale = SCNVector3(0, 0, 0)
            routes.addChildNode(mark); marks.append(mark)
            for name in s.via {
                let v = DB.cities[name]!
                let m = ball(0.05, .white); m.position = point(v.lng, v.lat, lift: 0.14); routes.addChildNode(m)
            }
        }
        refreshLabels()
        let first = stops[0].date, total = stops[stops.count - 1].date.timeIntervalSince(first)
        ticks = stops.map { total > 0 ? $0.date.timeIntervalSince(first) / total : 0 }
        makeStats()
        // 预先生成途中用到的季节贴图，避免换季时卡顿
        for s in stops { _ = seasonTexture(mapStyle, quarter(month(s.date))) }
        current = stops[0].date
        applySeason()
        avatar.isHidden = false
        playing = true
        synth.reset(); lastArrived = -1; finished = false
        paused = false
        var total9 = 0.0
        var times: [Double] = [0]
        for leg in legs {
            total9 += dwellTime(leg.from) + leg.walk
            times.append(total9)
        }
        total9 += 9 + 3.4 * stops[stops.count - 1].stay
        stationTimes = times
        arrival = nil; summary = nil
        clock.duration = total9; clock.t = 0
        followCamera()
        player.start(synth)
        startTimer()
    }

    private func zoomFactor(_ leg: Leg) -> CGFloat { max(0.3, min(1, leg.cum.last! / 3)) }

    private func tick(_ dt: Double) {
        time += dt
        if Music.shared.on { player.stop() }
        var t = time
        for (n, leg) in legs.enumerated() {
            let dwell = dwellTime(leg.from)
            if t < dwell {
                arrive(leg.from, leg.path[0], zoomFactor(leg), dt)
                return
            }
            t -= dwell
            if t < leg.walk {
                let w = t / leg.walk
                let e = 0.4 * w + 0.6 * w * w * (3 - 2 * w)
                let dist = CGFloat(e) * leg.cum.last!
                var i = 0
                while i < leg.path.count - 2 && leg.cum[i + 1] < dist { i += 1 }
                let a = leg.path[i], b = leg.path[i + 1]
                let u = (dist - leg.cum[i]) / max(0.0001, leg.cum[i + 1] - leg.cum[i])
                let p = SCNVector3(a.x + (b.x - a.x) * u, a.y + (b.y - a.y) * u, a.z + (b.z - a.z) * u)
                for (j, seg) in trails[n].enumerated() { seg.isHidden = j > i }
                var turn = atan2(b.x - a.x, b.z - a.z) - heading
                while turn > .pi { turn -= 2 * .pi }
                while turn < -.pi { turn += 2 * .pi }
                lastArrived = max(lastArrived, leg.from)
                heading += turn * CGFloat(1 - exp(-dt * 6))
                let zs = zoomFactor(leg)
                avatar.position = p
                avatar.eulerAngles.y = heading
                                figure.show(leg.mode, phase: time * 9, bank: turn)
                rideMode = leg.mode; hopY = 0
                synth.mood = 1; synth.ride = leg.mode
                synth.bpm = leg.mode == "car" ? 100 : leg.mode == "train" ? 112 : 124
                effects.puff(p, zs * 0.55, leg.mode)
                // 网页版的跟随镜头：长途中段拉高，目光略超前
                let len = leg.cum.last!
                let tt = min(1, max(0, (len - 8) / 22))
                let zw = CGFloat(pow(sin(Double.pi * w), 0.7)) * tt
                // 电影运镜：高度随里程连续变化，短途贴近，长途看全局
                let near: CGFloat = cinematic ? max(1.7, min(8, len * 0.8 + 0.9)) : (5 + 7 * tt) * zs
                let peak: CGFloat = cinematic ? max(near, min(45, len * 1.15 + 1.2)) : min(45, len * 1.1 + 14) * zs
                let arc: CGFloat = cinematic ? CGFloat(pow(sin(Double.pi * w), 0.7)) * min(1, len / 6) : zw
                let height: CGFloat = near + (peak - near) * (cinematic ? CGFloat(pow(sin(Double.pi * w), 0.7)) : zw)
                let end = leg.path.last!, start = leg.path[0]
                let dx = end.x - p.x, dz = end.z - p.z, dq = sqrt(dx * dx + dz * dz) + 0.01
                let lead = 2.5 * zs * min(1, dq / 3), blend = arc * 0.7
                let fx = p.x + dx / dq * lead, fz = p.z + dz / dq * lead
                let target = SCNVector3(fx + ((start.x + end.x) / 2 - fx) * blend, p.y * (1 - blend),
                                        fz + ((start.z + end.z) / 2 - fz) * blend)
                cineTarget = (end.x >= start.x ? -1 : 1) * CGFloat(sin(Double.pi * w)) * 0.45
                if cinematic {
                    // 每段换一个机位：背后、右侧、环绕、左侧、斜前方
                    let shots: [CGFloat] = [0, 0.22, -0.22, 0.14, -0.14]
                    cineTarget = swing(to: shots[n % shots.count] * CGFloat(sin(Double.pi * w)), 0.3)
                }
                aim(target, height * 0.78, height * 0.66, dt)
                let from = stops[leg.from], to = stops[leg.to]
                route = "\(modeIcon[leg.mode] ?? "") \(from.city) → \(to.city)"
                let day1 = min(86400, to.date.timeIntervalSince(from.date))
                show(to.date.addingTimeInterval(-day1 * (1 - Double(e))))
                if !info.isEmpty { info = "" }
                if arrival != nil { arrival = nil }
                if summary != nil { summary = nil }
                if !stamp.isEmpty { stamp = "" }
                animate(dt, p, zs)
                return
            }
            for seg in trails[n] { seg.isHidden = false }
            t -= leg.walk
        }
        let last = stops.count - 1
        if t < 3.4 * stops[last].stay { arrive(last, legs[last - 1].path.last!, zoomFactor(legs[last - 1]), dt); return }
        synth.mood = 3; synth.ride = nil
        cineTarget = swing(to: CGFloat(sin(time * 0.25)) * 0.12)
        let c = stops.map { DB.cities[$0.city]! }
        let lng = c.map { $0.lng }, lat = c.map { $0.lat }
        let span = max((lng.max()! - lng.min()!) * 0.85, (lat.max()! - lat.min()!) * 1.4) + 6
        aim(point((lng.max()! + lng.min()!) / 2, (lat.max()! + lat.min()!) / 2), CGFloat(max(12, span * 0.82)), CGFloat(max(8, span * 0.62)), dt)
        route = "旅行结束 🎉 \(stops[last].city) · 约 \(Int(legs.reduce(0) { $0 + $1.km })) 公里"
        stamp = ""; progress = 1
        var byMode: [String: Double] = [:]
        for leg in legs { byMode[leg.mode, default: 0] += leg.km }
        let days = Int((stops[last].date.timeIntervalSince(stops[0].date) / 86400).rounded()) + 1
        if summary == nil {
            let modes: [(String, Int)] = byMode.map { ($0.key, Int($0.value.rounded())) }.sorted { $0.1 > $1.1 }
            summary = Summary(days: days, cities: stops.count, km: Int(byMode.values.reduce(0, +).rounded()), modes: modes)
        }
        let parts: [String] = byMode.map { item -> String in
            let icon: String = modeIcon[item.key] ?? ""
            return "\(icon) \(Int(item.value.rounded())) 公里"
        }
        let joined: String = parts.sorted().joined(separator: "  ")
        info = "🎉 旅行总结\n共 \(days) 天 · \(stops.count) 座城市\n\(joined)"
        animate(dt, focus, 1)
        if t > 9 {
            finished = true
            if !recording { timer?.invalidate(); playing = false }
        }
    }

    private func arrive(_ k: Int, _ p: SCNVector3, _ zs: CGFloat, _ dt: Double) {
        let s = stops[k]
        synth.mood = 2; synth.ride = nil
        if lastArrived != k {
            lastArrived = k
            arrivedAt = time
            if k > 0 { synth.chime(); effects.burst(p, zs) }
        }
        avatar.position = p
        heading *= CGFloat(exp(-dt * 6))
        avatar.eulerAngles.y = heading
                figure.show(nil, phase: 0, bank: 0)
        rideMode = nil; hopY = 0
        let hop = time - arrivedAt
        if hop < 0.7 { hopY = CGFloat(sin(hop / 0.7 * .pi)) * 0.5 * zs }
        aim(SCNVector3(p.x, p.y + 0.3 * zs, p.z), 4.6 * zs, 7 * zs, dt)
        // 到站后绕着人物缓慢环绕
        cineTarget = cinematic ? swing(to: CGFloat(sin((time - arrivedAt) * 0.4)) * 0.14, 0.3) : swing(to: -0.4 + CGFloat(min(4, time - arrivedAt)) * 0.2)
        route = "到达 \(s.city)"
        show(s.date)
        var lines: [String] = []
        if showCard, let c = DB.cards[s.city] { lines = ["📍 " + s.city + " · " + c.title, "🍜 " + c.food, "🏞 " + c.spots] }
        if !s.note.isEmpty { lines.append("📝 " + s.note) }
        info = lines.joined(separator: "\n")
        let kind = k == 0 ? "出发" : k == stops.count - 1 ? "终点" : "抵达"
        if arrival?.city != s.city {
            let c = showCard ? DB.cards[s.city] : nil
            arrival = Arrival(city: s.city, kind: kind, title: c?.title ?? "", food: c?.food ?? "", spots: c?.spots ?? "",
                              note: s.note, date: dayFormat.string(from: s.date))
        }
        if summary != nil { summary = nil }
        stamp = "\(kind)\n\(s.city)\n\(dayFormat.string(from: s.date).dropFirst(5))"
        animate(dt, p, zs)
    }

    // 地标弹出动画和特效
    private func animate(_ dt: Double, _ p: SCNVector3, _ zs: CGFloat) {
        updateMarks()
        effects.update(CGFloat(dt), around: SCNVector3(focus.x, 0, focus.z), scale: max(0.4, zs))
    }

    private func aim(_ target: SCNVector3, _ height: CGFloat, _ back: CGFloat, _ dt: Double) {
        if holdView { applyCamera(); return }
        let v: (CGFloat, CGFloat) = [(1, 1), (0.45, 0.8), (1.8, 0.6), (0.35, 1.7)][view]
        let k = CGFloat(1 - exp(-dt * 2.4))
        focus = SCNVector3(focus.x + (target.x - focus.x) * k, focus.y + (target.y - focus.y) * k, focus.z + (target.z - focus.z) * k)
        cineYaw += (cineTarget - cineYaw) * k
        ambience.childNode(withName: "clouds", recursively: false)?.opacity = min(1, max(0, (camH - 7) / 14))
        camH += (height * v.0 - camH) * k
        camB += (back * v.1 - camB) * k
        applyCamera()
    }

    private func show(_ d: Date) {
        current = d
        if season == 0 && quarter(month(d)) != shownQuarter { applySeason() }
        let first = stops[0].date, total = stops[stops.count - 1].date.timeIntervalSince(first)
        let text = dayFormat.string(from: d)
        if text != date { date = text; day = "第 \(Int(d.timeIntervalSince(first) / 86400) + 1) 天" }
        let p = total > 0 ? d.timeIntervalSince(first) / total : 0
        if abs(p - progress) > 0.004 { progress = p }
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

    private func refreshLabels() {
        var list: [MapLabel] = []
        for s in stops {
            for n in [s.city] + s.via {
                let c = DB.cities[n]!
                list.append(MapLabel(text: n, pos: point(c.lng, c.lat), kind: 0))
            }
        }
        let taken = Set(list.map { $0.text })
        labels = showNames ? list + baseLabels.filter { $0.kind != 3 || !taken.contains($0.text) } : list
        labelVersion += 1
    }

    func savePreview() {
        if let image = preview, savePNG(image, previewName) { message = "已保存" + previewName; preview = nil }
    }

    func applyCamera() {
        let dist = sqrt(camH * camH + camB * camB) * userZoom
        let pitch = min(1.5, max(0.12, atan2(camH, camB) + userPitch))
        let c = SCNVector3(focus.x + pan.x, focus.y, focus.z + pan.y)
        camera.position = SCNVector3(c.x + sin(userYaw + cineYaw) * cos(pitch) * dist, c.y + sin(pitch) * dist,
                                     c.z + cos(userYaw + cineYaw) * cos(pitch) * dist)
        camera.look(at: c)
        updateMarks()
    }
    // 城市建筑按到镜头的距离缩放，屏幕上大小不变
    private func updateMarks() {
        // 卡通角色保持约 30~40 点大小
        for toy in toys.childNodes {
            let s = max(0.01, -camera.convertPosition(toy.position, from: nil).z) * 0.033
            toy.scale = SCNVector3(s, s, s)
        }
        updateHeat()
        // 热点立牌固定屏幕大小；拉远时只留最热门的
        for spot in hot.childNodes where spot.childNodes.count == 2 {
            let depth = max(0.01, -camera.convertPosition(spot.position, from: nil).z)
            let stand = spot.childNodes[1]
            stand.isHidden = depth > 28 && spot.name != "3"
            let s = depth * 0.055
            stand.scale = SCNVector3(s, s, s)
        }
        // 航线固定线宽：半径随到镜头的距离缩放（彩色线约 5 点，白边约 8 点）
        for group in trails.joined() where group.childNodes.count == 2 {
            let line = group.childNodes[0], edge = group.childNodes[1]
            guard let a = line.geometry as? SCNCylinder, let b = edge.geometry as? SCNCylinder else { continue }
            let depth = max(0.01, -camera.convertPosition(line.position, from: nil).z)
            let core = depth * 0.0017, rim = depth * 0.0027
            line.scale = SCNVector3(core / a.radius, 1, core / a.radius)
            edge.scale = SCNVector3(rim / b.radius, 1, rim / b.radius)
            edge.position.y = line.position.y - core
        }
        // 人物和交通工具同样按屏幕尺寸缩放，远近看起来一样大
        let a = max(0.01, -camera.convertPosition(avatar.position, from: nil).z) * 0.048
        avatar.scale = SCNVector3(a, a, a)
        standOnGround(a)
        for (k, m) in marks.enumerated() {
            let depth = -camera.convertPosition(m.position, from: nil).z
            let age = time - arrivedAt
            let bounce: CGFloat = k == lastArrived && age < 0.6 ? CGFloat(1 + 0.3 * sin(age / 0.6 * .pi)) : 1
            let s = k <= lastArrived ? max(0.01, depth) * 0.056 * bounce : 0
            m.scale = SCNVector3(min(s, 0.7), min(s, 0.7), min(s, 0.7))
            // 建筑偏在城市旁边，按它脚下的地面高度落地
            if s > 0, m.childNodes.count > 1 {
                let s = min(s, 0.7)
                let plinth = m.childNodes[0], model = m.childNodes[1]
                let dy = (groundY(m.position.x + plinth.position.x * s, m.position.z + plinth.position.z * s) - m.position.y) / s
                plinth.position.y = dy - 0.04
                model.position.y = dy + 0.03
            }
        }
    }
    // 次数 = 已保存行程 + 本次已到达的站；同一城市同一天只算一次
    private func updateHeat() {
        hot.isHidden = !showHot
        let current = rows.map { $0.c + $0.d }.joined()
        var visits = Set<String>()
        for trip in saved.values where trip.r.map({ $0.c + $0.d }).joined() != current {
            for row in trip.r where DB.cities[row.c] != nil { visits.insert(row.c + "|" + row.d) }
        }
        for stop in stops.prefix(max(0, lastArrived + 1)) { visits.insert(stop.city + "|" + dayFormat.string(from: stop.date)) }
        let key = visits.sorted().joined()
        if key == heatKey { return }
        heatKey = key
        heat.childNodes.forEach { $0.removeFromParentNode() }
        var counts: [String: Int] = [:]
        for visit in visits { counts[String(visit.split(separator: "|")[0]), default: 0] += 1 }
        for (name, count) in counts {
            if let c = DB.cities[name] { heat.addChildNode(heatPatch(c.lng, c.lat, count)) }
        }
    }
    // 人和车贴地；火车、汽车随坡度俯仰；飞机保持航线高度
    private func standOnGround(_ a: CGFloat) {
        let yaw = heading
        var pitch: CGFloat = 0
        blob.isHidden = rideMode == "plane"
        if rideMode != "plane" {
            let x = avatar.position.x, z = avatar.position.z
            var y = groundY(x, z)
            if rideMode == "train" || rideMode == "car" {
                let front = (rideMode == "train" ? 0.6 : 0.4) * a, back = (rideMode == "train" ? 2.5 : 0.4) * a
                let hy = groundY(x + sin(yaw) * front, z + cos(yaw) * front)
                let ty = groundY(x - sin(yaw) * back, z - cos(yaw) * back)
                pitch = -atan2(hy - ty, front + back)
                y = max(y, ty + (hy - ty) * back / (front + back))
            }
            avatar.position.y = y + hopY
        }
        avatar.simdOrientation = simd_quatf(angle: Float(yaw), axis: simd_float3(0, 1, 0))
            * simd_quatf(angle: Float(pitch), axis: simd_float3(1, 0, 0))
        let train = rideMode == "train", car = rideMode == "car"
        let wide: CGFloat = train ? 0.75 : (car ? 0.85 : 0.5)
        let long: CGFloat = train ? 3.6 : (car ? 1.3 : 0.5)
        blob.scale = SCNVector3(wide, long, 1)
        blob.position.z = train ? -0.95 : 0
    }
    func zoom(_ factor: CGFloat) { userZoom = min(4, max(0.2, userZoom * factor)); applyCamera() }
    func orbit(_ dx: CGFloat, _ dy: CGFloat) { userYaw += dx * 0.006; userPitch -= dy * 0.005; applyCamera() }
    func drag(_ dx: CGFloat, _ dy: CGFloat) {
        let k = sqrt(camH * camH + camB * camB) * userZoom * 0.0015
        let yaw = userYaw + cineYaw
        pan.x += (-dx * cos(yaw) - dy * sin(yaw)) * k
        pan.y += (dx * sin(yaw) - dy * cos(yaw)) * k
        applyCamera()
    }
    private var holdView = false
    // 回到跟随镜头
    func followCamera() {
        holdView = false
        cineYaw = 0; cineTarget = 0; userZoom = 1; userYaw = 0; userPitch = 0; pan = .zero
        if !playing { focus = SCNVector3(-1, 0, 0); camH = 32; camB = 27 }
        applyCamera()
    }
    func resetCamera() {
        holdView = true
        cineYaw = 0; cineTarget = 0; userZoom = 1; userYaw = 0; userPitch = 0; pan = .zero
        view = 0
        focus = SCNVector3(-1, 0, 0); camH = 32; camB = 27
        ambience.childNode(withName: "clouds", recursively: false)?.opacity = 1
        applyCamera()
    }
    // 俯视地图 / 立体地形 切换
    func toggleTilt() { userPitch = userPitch > 0.2 ? 0 : 0.9; applyCamera() }

    func applyLight() {
        let day = max(0, sin((hour - 6) / 12 * Double.pi))
        let warm = max(0, 1 - day * 1.6)
        sunNode.eulerAngles = SCNVector3(-(0.25 + day * 0.9), (hour - 12) / 12 * 1.8, 0)
        sunNode.light?.color = NSColor(red: 1, green: CGFloat(0.93 - warm * 0.33), blue: CGFloat(0.82 - warm * 0.5), alpha: 1)
        sunNode.light?.intensity = CGFloat(120 + day * 800)
        ambNode.light?.color = day > 0.05 ? hex(0xffffff) : hex(0x9fb0e0)
        ambNode.light?.intensity = CGFloat(380 + day * 320)
        sunNode.light?.intensity = CGFloat(100 + day * 500)
        // 地图本身不受光照，用叠色表现晨昏和夜晚
        let d = CGFloat(min(1, day * 2.5))
        let shade = NSColor(red: 0.55 + 0.45 * d, green: 0.6 + 0.4 * d, blue: 0.75 + 0.25 * d, alpha: 1)
        world.geometry?.firstMaterial?.multiply.contents = shade
        world.geometry?.firstMaterial?.lightingModel = .constant
        applySeason()
    }

    private func startTimer() {
        timer?.invalidate()
        var before = CACurrentMediaTime()
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            // 按真实流逝时间推进，掉帧时动作也保持匀速
            let now = CACurrentMediaTime(), dt = min(0.05, now - before)
            before = now
            guard let self = self, !self.paused else { return }
            self.tick(dt * self.rate)
            self.clock.t = min(self.time, self.clock.duration)
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func togglePause() {
        holdView = false
        if !playing { play(); return }
        paused.toggle()
        if paused { player.stop() } else { player.start(synth) }
    }

    func seek(_ to: Double) {
        holdView = false
        if legs.isEmpty || recording { return }
        trails.joined().forEach { $0.isHidden = true }
        marks.forEach { $0.scale = SCNVector3(0, 0, 0) }
        lastArrived = -1; finished = false; playing = true
        time = to - 0.6
        tick(0.6)
        clock.t = to
        if timer?.isValid != true { startTimer() }
    }

    func saveFile() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = (title.isEmpty ? "我的行程" : title) + ".json"
        if panel.runModal() == .OK, let url = panel.url {
            try? JSONEncoder().encode(Trip(t: title, r: rows)).write(to: url)
        }
    }
    func openFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        if let d = try? Data(contentsOf: url), let trip = try? JSONDecoder().decode(Trip.self, from: d) { apply(trip) }
        else { message = "无法读取该行程文件" }
    }

    private func dress() {
        figure.root.removeFromParentNode()
        figure = Figure(look)
        avatar.addChildNode(figure.root)
    }

    private func quarter(_ month: Int) -> Int { month == 12 || month < 3 ? 0 : month < 6 ? 1 : month < 9 ? 2 : 3 }
    private func month(_ d: Date) -> Int { Calendar.current.component(.month, from: d) }

    // 季节跟随当前行程日期；未出发时跟随第一站日期
    private func applySeason() {
        let date = current ?? rows.first.flatMap { dayFormat.date(from: $0.d) } ?? Date()
        let q = quarter(season == 0 ? month(date) : season)
        shownQuarter = q
        let d = CGFloat(min(1, max(0, sin((hour - 6) / 12 * Double.pi)) * 2.5))
        let night = (r: 0.55 + 0.45 * d, g: 0.6 + 0.4 * d, b: 0.75 + 0.25 * d)
        let tints: [(CGFloat, CGFloat, CGFloat)] = [(0.93, 0.96, 1), (0.98, 1, 0.97), (1, 1, 1), (1, 0.95, 0.89)]
        let t = tints[q]
        let shade = NSColor(red: t.0 * night.r, green: t.1 * night.g, blue: t.2 * night.b, alpha: 1)
        let plain = NSColor(red: night.r, green: night.g, blue: night.b, alpha: 1)
        terrain.geometry?.firstMaterial?.diffuse.contents = seasonTexture(mapStyle, q)
        terrain.geometry?.firstMaterial?.multiply.contents = mapStyle == 0 ? plain : shade
        world.geometry?.firstMaterial?.multiply.contents = shade
        forest.season(q)
        effects.setSeason(showFalling ? q : 2)
        let skies = [rgb(232, 240, 248), rgb(236, 246, 240), rgb(228, 242, 250), rgb(248, 240, 228)]
        scene.background.contents = skies[q]
        scene.fogColor = skies[q]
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
        map.lockFocus()
        drawLabels(labels, camera: camera, size: map.size, scale: 1.6)
        map.unlockFocus()
        let image = makePage(kind, title: title, stops: stops, km: legs.reduce(0) { $0 + $1.km },
                             current: min(max(0, lastArrived), stops.count - 1), map: map, photo: photo)
        previewName = kind.rawValue; preview = image
    }

    private var lastProgress = 0.0, lastFrame = 0
    func cancelRecording(_ reason: String = "已停止录制") {
        timer?.invalidate(); recorder?.cancel(); recorder = nil
        recording = false; playing = false; message = reason
    }

    func record() {
        if recording { cancelRecording(); return }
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
        lastProgress = CACurrentMediaTime(); lastFrame = 0
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 120, repeats: true) { [weak self] _ in self?.recordFrame() }
    }

    private func recordFrame() {
        guard let r = recorder else { return }
        if r.failed { cancelRecording("录制失败"); return }
        if r.frames != lastFrame {
            lastFrame = r.frames; lastProgress = CACurrentMediaTime()
            if r.frames % 15 == 0 {
                clock.t = min(time, clock.duration)
                message = "正在录制… \(Int(100 * min(1, time / max(1, clock.duration))))%（再点录制按钮可停止）"
            }
        } else if CACurrentMediaTime() - lastProgress > 10 { cancelRecording("录制没有进展，已自动停止"); return }
        if !r.ready { return }
        tick(rate / Double(Recorder.fps))  // 导出视频跟随所选速度
        if finished { tail += 1 }
        r.append(samples: synth.render(44100 / Recorder.fps), header: "\(route)\n\(date)  \(day)", info: info, stamp: stamp, labels: labels,
                 mark: watermark.isEmpty ? "地图旅行动画 3D" : watermark)
        if tail >= 3 * Recorder.fps {
            timer?.invalidate(); recorder = nil
            r.finish { [weak self] ok in
                self?.recording = false
                self?.playing = false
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


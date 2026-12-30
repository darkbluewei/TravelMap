import SceneKit
import AppKit

// 屏幕文字：缩放地图时字号不变，重叠的自动隐藏
struct MapLabel { let text: String; let pos: SCNVector3; let kind: Int }  // 0 行程站点 1 省 2 名胜 3 城市

let baseLabels: [MapLabel] = {
    var list: [MapLabel] = []
    var best: [String: [(Double, Double)]] = [:]
    for r in chinaRings where r.pts.count > (best[r.name]?.count ?? 0) { best[r.name] = r.pts }
    for (name, p) in best where !name.isEmpty {
        let xs = p.map { $0.0 }, ys = p.map { $0.1 }
        list.append(MapLabel(text: name, pos: point((xs.min()! + xs.max()!) / 2, (ys.min()! + ys.max()!) / 2), kind: 1))
    }
    for m in famousPeaks {
        let p = point(m.lng, m.lat)
        list.insert(MapLabel(text: "▲ " + m.name, pos: SCNVector3(p.x, p.y + m.height * 0.7 + 0.05, p.z), kind: 2), at: 0)
    }
    let places: [(String, Double, Double)] = [("长江", 111.5, 30.9), ("黄河", 108.4, 40.9), ("珠江", 109.8, 23.9), ("峨眉山", 103.3, 30.0),
        ("长白山", 128.1, 42.6), ("珠峰", 86.9, 28.6), ("天山", 84, 44.3), ("昆仑山", 88, 36.9), ("秦岭", 108, 34.5), ("太行山", 113.6, 38.7)]
    for n in [("俄罗斯", 45.0, 57.0), ("白俄罗斯", 28.0, 54.6), ("吉尔吉斯斯坦", 75.5, 41.3)] {
        list.append(MapLabel(text: n.0, pos: point(n.1, n.2), kind: 1))
    }
    let major = "北京 天津 上海 广州 深圳 成都 重庆 西安 武汉 杭州 南京 长沙 昆明 南宁 沈阳 哈尔滨 兰州 乌鲁木齐 拉萨 郑州 济南 贵阳 莫斯科 明斯克 比什凯克"
    for (i, name) in major.split(separator: " ").map(String.init).enumerated() {
        if let c = DB.cities[name] { list.insert(MapLabel(text: name, pos: point(c.lng, c.lat), kind: 4), at: i) }
    }
    for p in places { list.append(MapLabel(text: p.0, pos: point(p.1, p.2), kind: 2)) }
    for name in DB.cities.keys.sorted() {
        let c = DB.cities[name]!
        list.append(MapLabel(text: name, pos: point(c.lng, c.lat), kind: 3))
    }
    return list
}()

func drawLabels(_ labels: [MapLabel], camera: SCNNode, size: CGSize, scale: CGFloat) {
    let fov = camera.camera?.fieldOfView ?? 48
    let f = size.height / 2 / tan(fov * .pi / 360)
    var used: [CGRect] = []
    // 城市标牌按 3:1 缩小：地图缩小 30%，字只缩小 10%（最小 70%）
    let distance = camera.position.y / max(0.1, -camera.worldFront.y)
    let mapScale = min(1, 20 / max(0.1, distance))
    let cityScale = max(0.7, 1 - (1 - mapScale) / 3)
    let styles: [(CGFloat, NSFont.Weight, Int)] = [(20, .heavy, 0xffffff), (13, .semibold, 0x6e5f4b), (12, .medium, 0x2b6c8f), (12, .medium, 0x55585c), (17, .bold, 0x2f2620)]
    for label in labels {
        let p = camera.convertPosition(label.pos, from: nil)
        if p.z >= -0.1 { continue }
        if label.kind == 3 && -p.z > 20 { continue }
        let x = size.width / 2 + p.x / -p.z * f, y = size.height / 2 + p.y / -p.z * f
        if x < 0 || y < 0 || x > size.width || y > size.height { continue }
        let st = styles[label.kind]
        let shrink: CGFloat = label.kind == 0 || label.kind == 4 ? cityScale : 1
        let font = NSFont.systemFont(ofSize: st.0 * scale * shrink, weight: st.1)
        let text = label.text as NSString
        let box = text.size(withAttributes: [.font: font])
        // 站名、城市名紧贴地面锚点下方；山名坐在山顶上
        let pinned = label.kind == 0 || label.kind == 3 || label.kind == 4
        let dy: CGFloat = pinned ? -box.height - (label.kind == 0 ? 8 : 4) * scale
            : label.text.hasPrefix("▲") ? 0 : -box.height / 2
        let rect = CGRect(x: x - box.width / 2, y: y + dy, width: box.width, height: box.height)
        let area = rect.insetBy(dx: -5 * scale, dy: -3 * scale)
        if used.contains(where: { $0.intersects(area) }) { continue }
        used.append(area)
        if pinned {
            let r = (label.kind == 0 ? 4 : 2.5) * scale
            let dot = NSBezierPath(ovalIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            NSColor.white.setStroke(); dot.lineWidth = 2 * scale; dot.stroke()
            (label.kind == 0 ? rgb(226, 104, 66) : hex(st.2)).setFill(); dot.fill()
        }
        if label.kind == 0 || label.kind == 4 {
            (label.kind == 0 ? rgb(226, 104, 66) : NSColor.white.withAlphaComponent(0.92)).setFill()
            NSBezierPath(roundedRect: area.insetBy(dx: -4, dy: -1), xRadius: area.height / 2, yRadius: area.height / 2).fill()
        } else {
            text.draw(at: rect.origin, withAttributes: [.font: font, .strokeColor: NSColor.white.withAlphaComponent(0.8), .strokeWidth: 14])
        }
        text.draw(at: rect.origin, withAttributes: [.font: font, .foregroundColor: hex(st.2)])
    }
}

final class LabelOverlay: NSView {
    weak var store: Store?
    private var timer: Timer?
    private var last = SCNMatrix4Identity
    private var version = -1
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidMoveToWindow() {
        timer?.invalidate()
        if window == nil { return }
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            guard let self = self, let s = self.store else { return }
            if !SCNMatrix4EqualToMatrix4(self.last, s.camera.transform) || self.version != s.labelVersion {
                self.last = s.camera.transform; self.version = s.labelVersion; self.needsDisplay = true
            }
        }
        RunLoop.main.add(t, forMode: .common); timer = t
    }
    override func setFrameSize(_ s: NSSize) { super.setFrameSize(s); needsDisplay = true }
    override func draw(_ dirtyRect: NSRect) {
        guard let s = store else { return }
        drawLabels(s.labels, camera: s.camera, size: bounds.size, scale: 1)
    }
}

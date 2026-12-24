import SceneKit
import AppKit

typealias Ring = (name: String, pts: [(Double, Double)])
func rings(_ file: String) -> [Ring] {
    DB.text(file).compactMap { line -> Ring? in
        let a = line.split(separator: "|", omittingEmptySubsequences: false)
        guard a.count == 2 else { return nil }
        let pts: [(Double, Double)] = a[1].split(separator: " ").compactMap { pair in
            let v = pair.split(separator: ",").compactMap { Double($0) }
            return v.count == 2 ? (v[0], v[1]) : nil
        }
        return pts.count > 2 ? (name: String(a[0]), pts: pts) : nil
    }
}
let chinaRings = rings("china")

// 海面（带浪花纹）+ 周边国家
func worldNode() -> SCNNode {
    let k = 20.0, w = 205, h = 87
    let image = NSImage(size: NSSize(width: Double(w) * k, height: Double(h) * k), flipped: false) { r in
        rgb(127, 195, 204).setFill(); r.fill()
        NSColor.white.withAlphaComponent(0.3).setStroke()
        for x in stride(from: 0.0, to: Double(r.width), by: 90) {
            for y in stride(from: 0.0, to: Double(r.height), by: 70) {
                let wave = NSBezierPath()
                let c = NSPoint(x: x + (Int(y / 70) % 2 == 0 ? 0 : 45), y: y)
                wave.appendArc(withCenter: c, radius: 10, startAngle: 30, endAngle: 150)
                wave.lineWidth = 2; wave.stroke()
            }
        }
        for ring in rings("world") {
            let p = NSBezierPath()
            for (i, q) in ring.pts.enumerated() {
                let pt = NSPoint(x: (q.0 + 25) * k, y: (q.1 + 15) * k)
                i == 0 ? p.move(to: pt) : p.line(to: pt)
            }
            p.close()
            rgb(222, 218, 190).setFill(); p.fill()
            rgb(170, 150, 120).setStroke(); p.lineWidth = 1.5; p.stroke()
        }
        return true
    }
    let plane = SCNPlane(width: CGFloat(Double(w) * 0.85), height: CGFloat(h))
    plane.firstMaterial?.diffuse.contents = image
    plane.firstMaterial?.diffuse.mipFilter = .linear
    let n = SCNNode(geometry: plane)
    n.eulerAngles.x = -.pi / 2
    n.position = SCNVector3((77.5 - 105) * 0.85, -0.03, 35 - 28.5)
    n.renderingOrder = -10
    return n
}

func provinceLabels() -> SCNNode {
    let root = SCNNode()
    var best: [String: [(Double, Double)]] = [:]
    for r in chinaRings where r.pts.count > (best[r.name]?.count ?? 0) { best[r.name] = r.pts }
    for (name, p) in best where !name.isEmpty {
        let lng = (p.map { $0.0 }.min()! + p.map { $0.0 }.max()!) / 2
        let lat = (p.map { $0.1 }.min()! + p.map { $0.1 }.max()!) / 2
        let t = SCNText(string: name, extrusionDepth: 0)
        t.font = NSFont.boldSystemFont(ofSize: 12)
        t.firstMaterial?.diffuse.contents = rgb(90, 70, 40).withAlphaComponent(0.65)
        t.firstMaterial?.lightingModel = .constant
        let n = SCNNode(geometry: t)
        let (lo, hi) = n.boundingBox
        n.pivot = SCNMatrix4MakeTranslation((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, 0)
        n.scale = SCNVector3(0.055, 0.055, 0.055)
        n.eulerAngles.x = -.pi / 2
        n.position = point(lng, lat, lift: 0.08)
        root.addChildNode(n)
    }
    return root
}

private func inside(_ x: Double, _ y: Double, _ w: [(Double, Double)]) -> Bool {
    var c = false
    var j = w.count - 1
    for i in 0..<w.count {
        let a = w[i], b = w[j]
        if (a.1 > y) != (b.1 > y) && x < (b.0 - a.0) * (y - a.1) / (b.1 - a.1) + a.0 { c.toggle() }
        j = i
    }
    return c
}

// 种树：随机数和密度规则沿用网页版
struct Forest {
    let root = SCNNode()
    private var crowns: [SCNGeometry] = []

    init() {
        var seed = 20240
        func rnd() -> Double { seed = seed * 16807 % 2147483647; return Double(seed) / 2147483647 }
        let groups = (0..<5).map { _ in SCNNode() }, trunks = SCNNode()
        let cones = (0..<5).map { _ in SCNCone(topRadius: 0, bottomRadius: 0.19, height: 0.55) }
        let trunk = SCNCylinder(radius: 0.035, height: 0.18)
        trunk.firstMaterial?.diffuse.contents = rgb(139, 90, 43)
        cones.forEach { $0.radialSegmentCount = 6 }
        trunk.radialSegmentCount = 5
        let cities = DB.cities.values.map { ($0.lng, $0.lat) }
        var total = 0
        for ring in chinaRings {
            let xs = ring.pts.map { $0.0 }, ys = ring.pts.map { $0.1 }
            let x0 = xs.min()!, x1 = xs.max()!, y0 = ys.min()!, y1 = ys.max()!
            let sparse = ["新疆", "西藏", "青海", "内蒙古", "甘肃", "宁夏"].contains(ring.name)
            var count = min(60, Int((x1 - x0) * 0.85 * (y1 - y0) * 0.25 * (sparse ? 0.25 : 1)))
            var tries = count * 6
            while tries > 0 && count > 0 {
                tries -= 1
                let x = x0 + rnd() * (x1 - x0), y = y0 + rnd() * (y1 - y0)
                if !inside(x, y, ring.pts) || cities.contains(where: { pow(($0.0 - x) * 0.85, 2) + pow($0.1 - y, 2) < 1 }) { continue }
                let s = CGFloat(0.7 + rnd() * 0.7), p = point(x, y)
                let c = SCNNode(geometry: cones[total % 5]), t = SCNNode(geometry: trunk)
                c.scale = SCNVector3(s, s, s); t.scale = c.scale
                c.position = SCNVector3(p.x, p.y + 0.43 * s, p.z)
                t.position = SCNVector3(p.x, p.y + 0.09 * s, p.z)
                groups[total % 5].addChildNode(c); trunks.addChildNode(t)
                count -= 1; total += 1
            }
        }
        for g in groups + [trunks] {
            let flat = g.flattenedClone()
            root.addChildNode(flat)
        }
        crowns = root.childNodes.prefix(5).compactMap { $0.geometry }
        season(2)
    }

    // q: 0 冬 1 春 2 夏 3 秋（颜色与网页版一致）
    func season(_ q: Int) {
        let palette = [[0xe8f0f2, 0xcfe0e4, 0xf7fbfc, 0x9fc4b0, 0xdde8ea], [0x7fcf6a, 0x9bdc7a, 0xf5b3c4, 0xffd3de, 0x8fd07a],
                       [0x4fa84a, 0x5fb85a, 0x8cc56a, 0xf0a6b4, 0x70c060], [0xe8923a, 0xd9602f, 0xf2c14e, 0xb85a2a, 0x8cc56a]][q]
        for (i, g) in crowns.enumerated() { g.firstMaterial?.diffuse.contents = hex(palette[i % 5]) }
    }
}

func hex(_ v: Int) -> NSColor { rgb(v >> 16 & 255, v >> 8 & 255, v & 255) }

// 彩纸、尾烟和季节飘落物。由时间线逐帧驱动，录制时也一致
final class Effects {
    private struct Bit { let node: SCNNode; var v: SCNVector3; var life: CGFloat; let gravity: CGFloat }
    let root = SCNNode()
    private var bits: [Bit] = []
    private let flakes = SCNNode()
    private var fall: CGFloat = 0

    init() { root.addChildNode(flakes) }

    private func spawn(_ color: NSColor, _ size: CGFloat, _ p: SCNVector3, _ v: SCNVector3, _ life: CGFloat, _ g: CGFloat) {
        let box = SCNBox(width: size, height: size, length: size, chamferRadius: size * 0.3)
        box.firstMaterial?.diffuse.contents = color
        let n = SCNNode(geometry: box); n.position = p
        root.addChildNode(n)
        bits.append(Bit(node: n, v: v, life: life, gravity: g))
    }
    func burst(_ p: SCNVector3, _ s: CGFloat) {
        for i in 0..<48 {
            let a = CGFloat.random(in: 0...6.28), sp = CGFloat.random(in: 1...3.2) * s
            spawn(hex([0xf5b3c4, 0xf4b942, 0x7fcf6a, 0x5ec8f2, 0xe57373, 0xb39ddb][i % 6]), 0.11 * s,
                  SCNVector3(p.x, p.y + 0.8 * s, p.z),
                  SCNVector3(cos(a) * sp, CGFloat.random(in: 3...6) * s, sin(a) * sp), 2, 6 * s)
        }
    }
    func puff(_ p: SCNVector3, _ s: CGFloat, _ mode: String) {
        spawn(mode == "car" ? hex(0xd9c7a0) : .white, 0.14 * s, p,
              SCNVector3(CGFloat.random(in: -0.3...0.3) * s, 0.5 * s, CGFloat.random(in: -0.3...0.3) * s), 0.8, 0)
    }
    func setSeason(_ q: Int) {
        flakes.childNodes.forEach { $0.removeFromParentNode() }
        if q == 2 { return }
        let g = SCNSphere(radius: q == 0 ? 0.045 : 0.06)
        g.segmentCount = 6
        g.firstMaterial?.diffuse.contents = [NSColor.white, hex(0xf5b3c4), .white, hex(0xe8923a)][q]
        for _ in 0..<140 {
            let n = SCNNode(geometry: g)
            n.position = SCNVector3(CGFloat.random(in: -8...8), CGFloat.random(in: 0...6), CGFloat.random(in: -7...7))
            flakes.addChildNode(n)
        }
    }
    func update(_ dt: CGFloat, around p: SCNVector3, scale s: CGFloat) {
        for i in bits.indices {
            bits[i].life -= dt
            bits[i].v.y -= bits[i].gravity * dt
            let n = bits[i].node, v = bits[i].v
            n.position = SCNVector3(n.position.x + v.x * dt, n.position.y + v.y * dt, n.position.z + v.z * dt)
            n.eulerAngles.x += 6 * dt
            n.opacity = min(1, max(0, bits[i].life * 2))
        }
        bits.filter { $0.life <= 0 }.forEach { $0.node.removeFromParentNode() }
        bits.removeAll { $0.life <= 0 }
        fall += dt
        flakes.position = p
        flakes.scale = SCNVector3(s, s, s)
        for (i, n) in flakes.childNodes.enumerated() {
            n.position.y -= dt * 0.8
            n.position.x += sin(fall * 1.5 + CGFloat(i)) * dt * 0.4
            if n.position.y < 0 { n.position.y = 6 }
        }
    }
}

// 河流、山脉、地名（坐标与网页版一致）
func sceneryNode() -> SCNNode {
    let root = SCNNode(), names = SCNNode()
    for r in rings("rivers") {
        for i in 1..<r.pts.count {
            if let seg = tube(point(r.pts[i - 1].0, r.pts[i - 1].1, lift: 0.05), point(r.pts[i].0, r.pts[i].1, lift: 0.05), 0.07, hex(0x4fa8d8)) {
                root.addChildNode(seg)
            }
        }
    }
    for line in DB.text("mountains") {
        let v = line.split(separator: ",").compactMap { Double($0) }
        if v.count != 4 { continue }
        let p = point(v[0], v[1]), k = CGFloat(v[2])
        for (dx, scale) in [(CGFloat(0), CGFloat(1)), (0.55, 0.65), (-0.5, 0.55)] {
            let h = k * scale
            let cone = SCNCone(topRadius: 0, bottomRadius: 0.55 * h, height: h)
            cone.radialSegmentCount = 7
            cone.firstMaterial?.diffuse.contents = hex(0x7bb07f)
            let n = SCNNode(geometry: cone)
            n.position = SCNVector3(p.x + dx * k, p.y + h / 2, p.z)
            root.addChildNode(n)
            if v[3] > 0 {
                let cap = SCNCone(topRadius: 0, bottomRadius: 0.17 * h, height: 0.3 * h)
                cap.radialSegmentCount = 7
                cap.firstMaterial?.diffuse.contents = NSColor.white
                let c = SCNNode(geometry: cap)
                c.position = SCNVector3(n.position.x, p.y + 0.86 * h, p.z)
                root.addChildNode(c)
            }
        }
    }
    func flat(_ text: String, _ lng: Double, _ lat: Double, _ size: CGFloat, _ color: NSColor) {
        let t = SCNText(string: text, extrusionDepth: 0)
        t.font = NSFont.boldSystemFont(ofSize: 10)
        t.flatness = 0.3
        t.firstMaterial?.diffuse.contents = color
        t.firstMaterial?.lightingModel = .constant
        let n = SCNNode(geometry: t)
        let (lo, hi) = n.boundingBox
        n.pivot = SCNMatrix4MakeTranslation((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, 0)
        n.scale = SCNVector3(size, size, size)
        n.eulerAngles.x = -.pi / 2
        n.position = point(lng, lat, lift: 0.1)
        names.addChildNode(n)
    }
    for (name, c) in DB.cities where !abroad.contains(name) {
        flat(name, c.lng, c.lat - 0.25, 0.022, hex(0x46371e).withAlphaComponent(0.6))
    }
    let places: [(String, Double, Double)] = [("长江", 111.5, 30.9), ("黄河", 108.4, 40.9), ("珠江", 109.8, 23.9), ("泰山", 117.1, 36.8),
        ("华山", 110.1, 35.0), ("黄山", 118.2, 30.7), ("峨眉山", 103.3, 30.0), ("长白山", 128.1, 42.6), ("珠峰", 86.9, 28.6),
        ("天山", 84, 44.3), ("昆仑山", 88, 36.9), ("秦岭", 108, 34.5), ("太行山", 113.6, 38.7)]
    for p in places { flat(p.0, p.1, p.2, 0.05, hex(0x2f5d73)) }
    root.addChildNode(names.flattenedClone())
    return root
}

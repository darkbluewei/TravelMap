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
        rgb(188, 220, 232).setFill(); r.fill()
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
            rgb(236, 234, 227).setFill(); p.fill()
            rgb(198, 192, 180).setStroke(); p.lineWidth = 1.5; p.stroke()
        }
        return true
    }
    let plane = SCNPlane(width: CGFloat(Double(w) * 0.85), height: CGFloat(h))
    plane.firstMaterial?.diffuse.contents = image
    plane.firstMaterial?.diffuse.mipFilter = .linear
    plane.firstMaterial?.diffuse.maxAnisotropy = 16
    let n = SCNNode(geometry: plane)
    n.eulerAngles.x = -.pi / 2
    n.position = SCNVector3((77.5 - 105) * 0.85, -0.03, 35 - 28.5)
    n.renderingOrder = -10
    return n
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
    private var crowns: [SCNMaterial] = []

    init() {
        var seed = 20240
        func rnd() -> Double { seed = seed * 16807 % 2147483647; return Double(seed) / 2147483647 }
        let groups = (0..<5).map { _ in SCNNode() }, trunks = SCNNode()
        let leaves = (0..<5).map { _ in mat(.white, shine: 0.08) }
        let balls = leaves.map { m -> SCNGeometry in
            let s = SCNSphere(radius: 0.12); s.segmentCount = 10; s.materials = [m]; return s
        }
        let pines = leaves.map { m -> SCNGeometry in
            let c = SCNCone(topRadius: 0, bottomRadius: 0.15, height: 0.22); c.radialSegmentCount = 9; c.materials = [m]; return c
        }
        let trunk = SCNCylinder(radius: 0.028, height: 0.18)
        trunk.materials = [mat(rgb(139, 90, 43), shine: 0.05)]
        trunk.radialSegmentCount = 6
        crowns = leaves
        let cities = DB.cities.values.map { ($0.lng, $0.lat) }
        var total = 0
        for ring in chinaRings {
            let xs = ring.pts.map { $0.0 }, ys = ring.pts.map { $0.1 }
            let x0 = xs.min()!, x1 = xs.max()!, y0 = ys.min()!, y1 = ys.max()!
            let sparse = ["新疆", "西藏", "青海", "内蒙古", "甘肃", "宁夏"].contains(ring.name)
            var count = min(30, Int((x1 - x0) * 0.85 * (y1 - y0) * 0.12 * (sparse ? 0.25 : 1)))
            var tries = count * 6
            while tries > 0 && count > 0 {
                tries -= 1
                let x = x0 + rnd() * (x1 - x0), y = y0 + rnd() * (y1 - y0)
                if !inside(x, y, ring.pts) || cities.contains(where: { pow(($0.0 - x) * 0.85, 2) + pow($0.1 - y, 2) < 1 }) { continue }
                let s = CGFloat(0.7 + rnd() * 0.7), p = point(x, y)
                let t = SCNNode(geometry: trunk)
                t.scale = SCNVector3(s, s, s)
                t.position = SCNVector3(p.x, p.y + 0.09 * s, p.z)
                trunks.addChildNode(t)
                let g = total % 5
                let parts: [(CGFloat, CGFloat, CGFloat)] = total % 3 == 0 ? [(0, 0.22, 1.1), (0, 0.33, 0.85), (0, 0.43, 0.6)]
                    : [(0, 0.27, 1), (0.08, 0.22, 0.72), (-0.07, 0.23, 0.66), (0.01, 0.37, 0.7)]
                for part in parts {
                    let c = SCNNode(geometry: total % 3 == 0 ? pines[g] : balls[g])
                    let k = s * part.2
                    c.scale = SCNVector3(k, k, k)
                    c.position = SCNVector3(p.x + part.0 * s, p.y + part.1 * s, p.z)
                    groups[g].addChildNode(c)
                }
                count -= 1; total += 1
            }
        }
        for g in groups + [trunks] {
            let flat = g.flattenedClone()
            root.addChildNode(flat)
        }
        season(2)
    }

    // q: 0 冬 1 春 2 夏 3 秋（颜色与网页版一致）
    func season(_ q: Int) {
        let palette = [[0xeef3f4, 0xdbe6e8, 0xf8fafb, 0xb5cdc0, 0xe4ecee], [0x9fd08c, 0xb5dc9a, 0xf2c6d0, 0xf8dde4, 0xa8d498],
                       [0x86bd7c, 0x97c98a, 0xa9d197, 0x7db57a, 0x9ccc8c], [0xe0ac6e, 0xd79064, 0xeac77c, 0xc99472, 0xb3c78f]][q]
        for (i, m) in crowns.enumerated() { m.diffuse.contents = hex(palette[i % 5]) }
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
        let g: SCNGeometry = q == 0 ? SCNSphere(radius: 0.028)
            : SCNBox(width: 0.075, height: 0.006, length: 0.048, chamferRadius: 0.003)
        g.firstMaterial?.diffuse.contents = [NSColor.white, hex(0xf3b8c8), .white, hex(0xd99a5b)][q]
        g.firstMaterial?.lightingModel = .constant
        for _ in 0..<100 {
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
            n.eulerAngles = SCNVector3(fall + CGFloat(i), fall * 0.7, CGFloat(i))
            n.position.x += sin(fall * 1.5 + CGFloat(i)) * dt * 0.4
            if n.position.y < 0 { n.position.y = 6 }
        }
    }
}

// 河流、山脉、地名（坐标与网页版一致）
func sceneryNode() -> SCNNode {
    let root = SCNNode()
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
        for (dx, dz, scale, seed) in [(CGFloat(0), CGFloat(0), CGFloat(1), 2), (0.6, 0.15, 0.68, 5), (-0.55, 0.2, 0.6, 9), (0.15, 0.45, 0.45, 4)] {
            let n = peak(0.6 * k * scale, k * scale * 1.15, seed + Int(v[0]))
            n.position = SCNVector3(p.x + dx * k, p.y - 0.02, p.z + dz * k)
            root.addChildNode(n)
        }
    }
    return root
}

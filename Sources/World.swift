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

// 外围世界底图（与地形同一数据源）
func worldNode() -> SCNNode {
    let w = 205, h = 87
    let plane = SCNPlane(width: CGFloat(Double(w) * 0.85), height: CGFloat(h))
    if let url = Bundle.main.url(forResource: "world", withExtension: "jpg") {
        plane.firstMaterial?.diffuse.contents = NSImage(contentsOf: url)
    }
    plane.firstMaterial?.diffuse.mipFilter = .linear
    plane.firstMaterial?.diffuse.maxAnisotropy = 16
    plane.firstMaterial?.lightingModel = .constant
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
            var count = min(14, Int((x1 - x0) * 0.85 * (y1 - y0) * 0.055 * (sparse ? 0.25 : 1)))
            var tries = count * 6
            while tries > 0 && count > 0 {
                tries -= 1
                let x = x0 + rnd() * (x1 - x0), y = y0 + rnd() * (y1 - y0)
                if !inside(x, y, ring.pts) || cities.contains(where: { pow(($0.0 - x) * 0.85, 2) + pow($0.1 - y, 2) < 1 }) { continue }
                let s = CGFloat(0.55 + rnd() * 0.45), p = point(x, y)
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
                       [0x86bd7c, 0x97c98a, 0xa9d197, 0x7db57a, 0x9ccc8c], [0xe8c9a0, 0xe2b496, 0xefdcae, 0xd9bba2, 0xc5d5ab]][q]
        for (i, m) in crowns.enumerated() { m.diffuse.contents = hex(palette[i % 5]) }
    }
}

func hex(_ v: Int) -> NSColor { rgb(v >> 16 & 255, v >> 8 & 255, v & 255) }

// 河流、山脉、地名（坐标与网页版一致）
func sceneryNode() -> SCNNode {
    let root = SCNNode()
    root.addChildNode(riverNode())
    root.addChildNode(famousNode())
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

let famousPeaks: [(name: String, lng: Double, lat: Double, height: CGFloat)] = [
    ("东岳泰山", 117.10, 36.26, 1.25), ("西岳华山", 110.09, 34.48, 1.4), ("南岳衡山", 112.69, 27.25, 1.15),
    ("北岳恒山", 113.73, 39.67, 1.2), ("中岳嵩山", 113.02, 34.51, 1.05), ("黄山", 118.17, 30.13, 1.3),
    ("庐山", 115.99, 29.55, 1.1), ("雁荡山", 121.06, 28.38, 0.95)]

func famousNode() -> SCNNode {
    let root = SCNNode()
    for (i, m) in famousPeaks.enumerated() {
        let group = SCNNode()
        group.position = point(m.lng, m.lat)
        let h = m.height * 0.7
        // 主峰加两座侧峰，山脚种松
        for (dx, dz, s, seed) in [(CGFloat(0), CGFloat(0), CGFloat(1), 1), (0.34, 0.12, 0.66, 4), (-0.3, 0.18, 0.55, 7)] {
            let n = peak(0.36 * h * s, h * s, seed + i * 3)
            n.position = SCNVector3(dx * h, -0.05, dz * h)
            group.addChildNode(n)
        }
        for k in 0..<7 {
            let a = CGFloat(k) * 0.9
            add(group, SCNCone(topRadius: 0, bottomRadius: 0.07, height: 0.2), hex(0x3f7d4c), cos(a) * 0.45 * h, 0.1, abs(sin(a)) * 0.42 * h)
        }
        // 山顶红色凉亭
        add(group, SCNBox(width: 0.09, height: 0.08, length: 0.09, chamferRadius: 0.01), hex(0xc0392b), 0, h - 0.03, 0)
        add(group, SCNPyramid(width: 0.17, height: 0.08, length: 0.17), hex(0xf0b23c), 0, h + 0.01, 0)
        root.addChildNode(group)
    }
    return root
}

import SceneKit
import SwiftUI
import AppKit

private func add(_ parent: SCNNode, _ g: SCNGeometry, _ color: NSColor,
                 _ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> SCNNode {
    g.firstMaterial?.diffuse.contents = color
    let n = SCNNode(geometry: g)
    n.position = SCNVector3(x, y, z)
    parent.addChildNode(n)
    return n
}
private func box(_ w: CGFloat, _ h: CGFloat, _ l: CGFloat) -> SCNBox {
    SCNBox(width: w, height: h, length: l, chamferRadius: min(w, h, l) * 0.3)
}

func tube(_ a: SCNVector3, _ b: SCNVector3, _ r: CGFloat, _ color: NSColor) -> SCNNode? {
    let dx = b.x - a.x, dy = b.y - a.y, dz = b.z - a.z
    let len = sqrt(dx * dx + dy * dy + dz * dz)
    if len < 0.001 { return nil }
    let c = SCNCylinder(radius: r, height: len * 1.05)
    c.radialSegmentCount = 6
    c.firstMaterial?.diffuse.contents = color
    let n = SCNNode(geometry: c)
    n.position = SCNVector3((a.x + b.x) / 2, (a.y + b.y) / 2, (a.z + b.z) / 2)
    n.look(at: b, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 1, 0))
    return n
}

// 小人与交通工具
struct Figure {
    let root = SCNNode()
    private let person = SCNNode()
    private var limbs: [SCNNode] = []
    private var rides: [String: SCNNode] = [:]

    init(_ look: Look) {
        let skin = rgb(255, 214, 176), shirt = NSColor(look.shirt), hair = NSColor(look.hair)
        root.addChildNode(person)
        let disc = SCNCylinder(radius: 0.34, height: 0.004)
        disc.firstMaterial?.lightingModel = .constant
        let shadow = add(root, disc, NSColor.black.withAlphaComponent(0.18), 0, 0.005, 0)
        shadow.name = "shadow"
        _ = add(person, SCNCapsule(capRadius: 0.13, height: 0.36), shirt, 0, 0.4, 0)
        _ = add(person, SCNSphere(radius: 0.17), skin, 0, 0.72, 0)
        _ = add(person, SCNSphere(radius: 0.175), hair, 0, 0.76, -0.035)
        if look.style == 0 { _ = add(person, SCNCylinder(radius: 0.15, height: 0.08), rgb(229, 72, 77), 0, 0.91, 0) }
        if look.style == 2 { _ = add(person, box(0.34, 0.36, 0.1), hair, 0, 0.6, -0.14) }
        if !look.chest.isEmpty {
            let t = SCNText(string: String(look.chest.prefix(10)), extrusionDepth: 0.2)
            t.font = NSFont.boldSystemFont(ofSize: 10)
            let n = add(person, t, .white, 0, 0.4, 0.14)
            let (lo, hi) = n.boundingBox
            let k = min(0.008, 0.24 / max(1, hi.x - lo.x))
            n.pivot = SCNMatrix4MakeTranslation((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, 0)
            n.scale = SCNVector3(k, k, k)
        }
        if look.pet > 0 {
            let fur = look.pet == 1 ? rgb(196, 138, 80) : rgb(150, 150, 158)
            _ = add(person, box(0.14, 0.14, 0.26), fur, 0.38, 0.14, -0.1)
            _ = add(person, SCNSphere(radius: 0.1), fur, 0.38, 0.27, 0.06)
            for x: CGFloat in [0.32, 0.44] {
                _ = add(person, SCNPyramid(width: 0.05, height: look.pet == 1 ? 0.06 : 0.1, length: 0.04), fur, x, 0.34, 0.06)
                _ = add(person, box(0.04, 0.1, 0.04), fur, x, 0.05, -0.1)
            }
        }
        for x: CGFloat in [-0.06, 0.06] { _ = add(person, SCNSphere(radius: 0.022), .black, x, 0.73, 0.163) }
        let parts: [(CGFloat, CGFloat, NSColor)] = [(-0.07, 0.28, .darkGray), (0.07, 0.28, .darkGray),
                                                     (0.17, 0.52, skin), (-0.17, 0.52, skin)]
        for (x, y, color) in parts {
            let joint = SCNNode()
            joint.position = SCNVector3(x, y, 0)
            _ = add(joint, SCNCapsule(capRadius: 0.045, height: 0.26), color, 0, -0.12, 0)
            person.addChildNode(joint)
            limbs.append(joint)
        }

        let car = SCNNode()
        _ = add(car, box(0.5, 0.2, 0.85), rgb(231, 76, 60), 0, 0.22, 0)
        _ = add(car, box(0.42, 0.16, 0.04), rgb(190, 225, 245), 0, 0.4, 0.18)
        for x: CGFloat in [-0.26, 0.26] {
            for z: CGFloat in [-0.28, 0.28] {
                let w = add(car, SCNCylinder(radius: 0.11, height: 0.08), .black, x, 0.11, z)
                w.eulerAngles.z = .pi / 2
            }
        }
        let train = SCNNode()
        for i in 0..<3 {
            let z = CGFloat(i) * -0.72
            _ = add(train, box(0.36, 0.34, 0.68), .white, 0, 0.27, z)
            _ = add(train, box(0.37, 0.09, 0.6), rgb(40, 100, 210), 0, 0.31, z)
        }
        let plane = SCNNode()
        let body = add(plane, SCNCapsule(capRadius: 0.14, height: 1.1), .white, 0, 0.2, 0)
        body.eulerAngles.x = .pi / 2
        _ = add(plane, box(1.3, 0.04, 0.26), rgb(229, 72, 77), 0, 0.2, 0.02)
        _ = add(plane, box(0.5, 0.03, 0.15), rgb(229, 72, 77), 0, 0.24, -0.47)
        _ = add(plane, box(0.04, 0.28, 0.17), rgb(229, 72, 77), 0, 0.38, -0.47)
        rides = ["car": car, "train": train, "plane": plane]
        for r in rides.values { r.isHidden = true; root.addChildNode(r) }
    }

    // mode 为 nil 表示下车站立
    func show(_ mode: String?, phase: Double, bank: CGFloat) {
        // 汽车颠簸、火车轻摇、飞机转弯时侧倾
        root.position.y = mode == "car" ? abs(CGFloat(sin(phase * 1.6))) * 0.035 : mode == "plane" ? CGFloat(sin(phase * 0.35)) * 0.05 : 0
        root.eulerAngles.z = mode == "plane" ? max(-0.5, min(0.5, -bank * 2)) : mode == "train" ? CGFloat(sin(phase)) * 0.015 : 0
        let seat: [String: (CGFloat, CGFloat)] = ["car": (0.22, -0.08), "train": (0.3, 0), "plane": (0.18, -0.05)]
        let at = mode.flatMap { seat[$0] } ?? (0, 0)
        person.position = SCNVector3(0, at.0, at.1)
        root.childNode(withName: "shadow", recursively: false)?.isHidden = mode == "plane"
        for (k, r) in rides { r.isHidden = k != mode }
        let swing = CGFloat(sin(phase)) * 0.2
        for (i, l) in limbs.enumerated() {
            l.eulerAngles.z = 0
            if mode == nil { l.eulerAngles.x = i % 2 == 0 ? swing : -swing }
            else if i < 2 { l.eulerAngles.x = -1.35 }
            else { l.eulerAngles.x = -1 }
        }
        // 火车上挥手
        if mode == "train" {
            limbs[2].eulerAngles.x = -0.3
            limbs[3].eulerAngles.x = 0
            limbs[3].eulerAngles.z = -2.5 - CGFloat(sin(phase * 0.5)) * 0.35
        }
    }
}

// 按城市类型生成地标
func landmark(_ type: String) -> SCNNode {
    let n = SCNNode()
    let red = rgb(192, 57, 43), gold = rgb(244, 185, 66), stone = rgb(201, 167, 122), green = rgb(79, 168, 74)
    switch type {
    case "pagoda", "gate":
        for i in 0..<3 {
            let w = 0.42 - CGFloat(i) * 0.09, y = CGFloat(i) * 0.26
            _ = add(n, box(w, 0.17, w), red, 0, y + 0.09, 0)
            _ = add(n, SCNPyramid(width: w * 1.6, height: 0.13, length: w * 1.6), gold, 0, y + 0.17, 0)
        }
    case "mount":
        for (x, h) in [(CGFloat(-0.2), CGFloat(0.55)), (0.15, 0.85)] {
            _ = add(n, SCNCone(topRadius: 0, bottomRadius: h * 0.45, height: h), rgb(111, 150, 100), x, h / 2, 0)
            _ = add(n, SCNCone(topRadius: 0, bottomRadius: h * 0.14, height: h * 0.3), .white, x, h * 0.86, 0)
        }
    case "tower", "canton":
        _ = add(n, SCNCone(topRadius: 0.03, bottomRadius: 0.13, height: 1), rgb(176, 190, 197), 0, 0.5, 0)
        _ = add(n, SCNSphere(radius: 0.13), red, 0, 0.6, 0)
    case "palm":
        _ = add(n, SCNCylinder(radius: 0.045, height: 0.6), rgb(139, 90, 43), 0, 0.3, 0)
        for i in 0..<6 {
            let leaf = SCNNode()
            leaf.position.y = 0.6
            leaf.eulerAngles = SCNVector3(0, CGFloat(i) * .pi / 3, -0.35)
            _ = add(leaf, box(0.36, 0.03, 0.11), green, 0.18, 0, 0)
            n.addChildNode(leaf)
        }
    case "ferris":
        let wheel = add(n, SCNTorus(ringRadius: 0.34, pipeRadius: 0.028), red, 0, 0.45, 0)
        wheel.eulerAngles.x = .pi / 2
        _ = add(n, SCNPyramid(width: 0.34, height: 0.45, length: 0.12), stone, 0, 0, 0)
    case "panda":
        _ = add(n, SCNSphere(radius: 0.28), .white, 0, 0.3, 0)
        for x: CGFloat in [-0.19, 0.19] { _ = add(n, SCNSphere(radius: 0.09), .black, x, 0.54, 0) }
        for x: CGFloat in [-0.1, 0.1] { _ = add(n, SCNSphere(radius: 0.06), .black, x, 0.34, 0.25) }
    case "dome":
        _ = add(n, box(0.45, 0.28, 0.45), rgb(243, 230, 200), 0, 0.14, 0)
        _ = add(n, SCNSphere(radius: 0.2), rgb(47, 168, 160), 0, 0.3, 0)
    case "lake":
        _ = add(n, SCNCylinder(radius: 0.4, height: 0.03), rgb(90, 170, 200), 0, 0.02, 0)
        _ = add(n, SCNPyramid(width: 0.28, height: 0.22, length: 0.28), red, 0, 0.04, 0)
    case "wall":
        _ = add(n, box(0.8, 0.22, 0.14), stone, 0, 0.11, 0)
        for x: CGFloat in [-0.35, 0.35] { _ = add(n, box(0.2, 0.45, 0.2), stone, x, 0.22, 0) }
    default:
        _ = add(n, SCNCylinder(radius: 0.025, height: 0.5), .darkGray, 0, 0.25, 0)
        _ = add(n, SCNSphere(radius: 0.13), red, 0, 0.55, 0)
    }
    return n
}

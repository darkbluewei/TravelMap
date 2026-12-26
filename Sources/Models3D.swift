import SceneKit
import SwiftUI

// 细节模型：人物、宠物、交通工具、城市地标
func mat(_ color: NSColor, shine: CGFloat = 0.3) -> SCNMaterial {
    let m = SCNMaterial()
    m.lightingModel = .blinn
    m.diffuse.contents = color
    m.specular.contents = NSColor(white: shine, alpha: 1)
    m.shininess = 0.4
    return m
}

@discardableResult
func add(_ parent: SCNNode, _ g: SCNGeometry, _ color: NSColor,
         _ x: CGFloat, _ y: CGFloat, _ z: CGFloat, shine: CGFloat = 0.3) -> SCNNode {
    g.materials = [mat(color, shine: shine)]
    let n = SCNNode(geometry: g)
    n.position = SCNVector3(x, y, z)
    parent.addChildNode(n)
    return n
}

private func box(_ w: CGFloat, _ h: CGFloat, _ l: CGFloat, _ r: CGFloat = 0.25) -> SCNBox {
    let b = SCNBox(width: w, height: h, length: l, chamferRadius: min(w, h, l) * r)
    b.chamferSegmentCount = 6
    return b
}
private func ballShape(_ r: CGFloat) -> SCNSphere { let s = SCNSphere(radius: r); s.segmentCount = 24; return s }
private func rod(_ r: CGFloat, _ h: CGFloat) -> SCNCylinder { SCNCylinder(radius: r, height: h) }
private func pill(_ r: CGFloat, _ h: CGFloat) -> SCNCapsule { SCNCapsule(capRadius: r, height: h) }

// 中式飞檐屋顶
private func roof(_ parent: SCNNode, _ w: CGFloat, _ h: CGFloat, _ color: NSColor, _ y: CGFloat) {
    let p = NSBezierPath()
    p.move(to: NSPoint(x: -w / 2, y: h * 0.28))
    p.curve(to: NSPoint(x: -w * 0.18, y: h), controlPoint1: NSPoint(x: -w * 0.36, y: h * 0.05), controlPoint2: NSPoint(x: -w * 0.24, y: h * 0.6))
    p.line(to: NSPoint(x: w * 0.18, y: h))
    p.curve(to: NSPoint(x: w / 2, y: h * 0.28), controlPoint1: NSPoint(x: w * 0.24, y: h * 0.6), controlPoint2: NSPoint(x: w * 0.36, y: h * 0.05))
    p.curve(to: NSPoint(x: -w / 2, y: h * 0.28), controlPoint1: NSPoint(x: w * 0.2, y: -h * 0.12), controlPoint2: NSPoint(x: -w * 0.2, y: -h * 0.12))
    p.close()
    p.flatness = 0.002
    let shape = SCNShape(path: p, extrusionDepth: w * 0.6)
    shape.chamferRadius = 0.008
    add(parent, shape, color, 0, y, 0, shine: 0.6)
    add(parent, box(w * 0.4, h * 0.12, 0.04), rgb(120, 70, 30), 0, y + h, 0)
    for x: CGFloat in [-0.2, 0.2] { add(parent, ballShape(0.022), rgb(244, 196, 80), x * w, y + h * 1.08, 0, shine: 0.9) }
}

func tube(_ a: SCNVector3, _ b: SCNVector3, _ r: CGFloat, _ color: NSColor) -> SCNNode? {
    let dx = b.x - a.x, dy = b.y - a.y, dz = b.z - a.z
    let len = sqrt(dx * dx + dy * dy + dz * dz)
    if len < 0.001 { return nil }
    let c = SCNCylinder(radius: r, height: len * 1.05)
    c.radialSegmentCount = 8
    c.firstMaterial?.diffuse.contents = color
    let n = SCNNode(geometry: c)
    n.position = SCNVector3((a.x + b.x) / 2, (a.y + b.y) / 2, (a.z + b.z) / 2)
    n.look(at: b, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 1, 0))
    return n
}

struct Figure {
    let root = SCNNode()
    private let person = SCNNode()
    private var limbs: [SCNNode] = []
    private var rides: [String: SCNNode] = [:]
    private var wheels: [SCNNode] = []
    private var tail: SCNNode?

    init(_ look: Look) {
        let skin = rgb(255, 216, 184), shirt = NSColor(look.shirt), hair = NSColor(look.hair)
        let pants = rgb(52, 62, 84), white = NSColor.white, dark = rgb(38, 30, 28)
        root.addChildNode(person)
        // 身体、衣领、纽扣、背包
        add(person, pill(0.125, 0.36), shirt, 0, 0.42, 0).scale = SCNVector3(1, 1, 0.82)
        add(person, rod(0.128, 0.05), dark, 0, 0.29, 0).scale = SCNVector3(1, 1, 0.82)
        for x: CGFloat in [-0.045, 0.045] {
            add(person, box(0.075, 0.03, 0.04), white, x, 0.565, 0.085).eulerAngles.z = x * 8
        }
        add(person, box(0.2, 0.24, 0.11, 0.45), rgb(233, 140, 56), 0, 0.44, -0.15)
        add(person, box(0.14, 0.09, 0.04), rgb(200, 105, 40), 0, 0.39, -0.215)
        for x: CGFloat in [-0.08, 0.08] { add(person, box(0.025, 0.22, 0.02), rgb(160, 85, 35), x, 0.47, 0.104) }
        add(person, rod(0.05, 0.06), skin, 0, 0.6, 0)

        // 头部五官
        let head = SCNNode(); head.position = SCNVector3(0, 0.76, 0); person.addChildNode(head)
        add(head, ballShape(0.19), skin, 0, 0, 0)
        for x: CGFloat in [-0.068, 0.068] {
            add(head, ballShape(0.032), white, x, 0.005, 0.163, shine: 0.8).scale = SCNVector3(1, 1.2, 0.6)
            add(head, ballShape(0.021), dark, x, 0, 0.18, shine: 1)
            add(head, ballShape(0.007), white, x + 0.008, 0.012, 0.199)
            add(head, pill(0.008, 0.055), hair, x, 0.062, 0.172).eulerAngles.z = .pi / 2 + x
            add(head, ballShape(0.026), rgb(250, 150, 140), x * 1.55, -0.045, 0.148).scale = SCNVector3(1, 0.6, 0.35)
            add(head, ballShape(0.035), skin, x * 2.75, -0.005, 0).scale = SCNVector3(0.6, 1, 0.8)
        }
        add(head, ballShape(0.018), rgb(240, 190, 160), 0, -0.035, 0.187)
        add(head, pill(0.008, 0.05), rgb(190, 90, 80), 0, -0.08, 0.172).eulerAngles.z = .pi / 2
        add(head, ballShape(0.198), hair, 0, 0.035, -0.032)
        for i in 0..<5 {
            let x = CGFloat(i - 2) * 0.055
            add(head, ballShape(0.055), hair, x, 0.14 - abs(x) * 0.25, 0.11).scale = SCNVector3(1, 0.7, 0.8)
        }
        if look.style == 0 {
            add(head, ballShape(0.17), rgb(229, 72, 77), 0, 0.115, -0.015).scale = SCNVector3(1.08, 0.66, 1.08)
            add(head, box(0.2, 0.022, 0.13, 0.5), rgb(200, 55, 62), 0, 0.14, 0.165)
            add(head, ballShape(0.022), white, 0, 0.228, -0.015)
        }
        if look.style == 2 {
            add(head, box(0.36, 0.34, 0.12, 0.5), hair, 0, -0.1, -0.13)
            for x: CGFloat in [-0.17, 0.17] { add(head, pill(0.045, 0.27), hair, x, -0.08, -0.02) }
        }
        if !look.chest.isEmpty {
            let t = SCNText(string: String(look.chest.prefix(10)), extrusionDepth: 0.2)
            t.font = NSFont.boldSystemFont(ofSize: 10)
            t.flatness = 0.1
            let n = add(person, t, white, 0, 0.42, 0.117)
            let (lo, hi) = n.boundingBox
            let k = min(0.008, 0.2 / max(1, hi.x - lo.x))
            n.pivot = SCNMatrix4MakeTranslation((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, 0)
            n.scale = SCNVector3(k, k, k)
        }

        // 四肢：腿 2 条、手臂 2 条
        let parts: [(CGFloat, CGFloat, Bool)] = [(-0.065, 0.29, true), (0.065, 0.29, true), (0.155, 0.53, false), (-0.155, 0.53, false)]
        for (x, y, isLeg) in parts {
            let joint = SCNNode(); joint.position = SCNVector3(x, y, 0)
            if isLeg {
                add(joint, pill(0.052, 0.25), pants, 0, -0.11, 0)
                add(joint, box(0.1, 0.065, 0.16, 0.45), rgb(226, 82, 70), 0, -0.245, 0.028)
                add(joint, box(0.104, 0.022, 0.165), white, 0, -0.278, 0.028)
            } else {
                add(joint, pill(0.045, 0.15), shirt, 0, -0.055, 0)
                add(joint, pill(0.033, 0.16), skin, 0, -0.165, 0)
                add(joint, ballShape(0.042), skin, 0, -0.245, 0)
            }
            person.addChildNode(joint)
            limbs.append(joint)
        }
        if look.pet > 0 { tail = makePet(dog: look.pet == 1) }
        rides = ["car": makeCar(), "train": makeTrain(), "plane": makePlane()]
        // 车厢多、机身长，单独再缩小
        rides["car"]?.scale = SCNVector3(0.85, 0.85, 0.85)
        rides["train"]?.scale = SCNVector3(0.6, 0.6, 0.6)
        rides["plane"]?.scale = SCNVector3(0.75, 0.75, 0.75)
        for r in rides.values { r.isHidden = true; root.addChildNode(r) }
    }

    private func makePet(dog: Bool) -> SCNNode {
        let pet = SCNNode(); pet.position = SCNVector3(0.4, 0, -0.08); person.addChildNode(pet)
        let fur = dog ? rgb(214, 152, 86) : rgb(146, 148, 160), pale = rgb(250, 238, 220)
        add(pet, pill(0.085, 0.27), fur, 0, 0.16, 0).eulerAngles.x = .pi / 2
        add(pet, ballShape(0.11), fur, 0, 0.3, 0.13)
        add(pet, ballShape(0.058), pale, 0, 0.27, 0.215).scale = SCNVector3(1, 0.75, 0.8)
        add(pet, ballShape(0.018), .black, 0, 0.29, 0.265)
        for x: CGFloat in [-0.045, 0.045] {
            add(pet, ballShape(0.017), .black, x, 0.33, 0.228, shine: 1)
            if dog { add(pet, pill(0.028, 0.11), rgb(150, 98, 52), x * 2.2, 0.33, 0.11).eulerAngles.z = x * 6 }
            else { add(pet, SCNPyramid(width: 0.065, height: 0.09, length: 0.03), fur, x * 1.4, 0.38, 0.13) }
            for z: CGFloat in [-0.08, 0.08] { add(pet, pill(0.028, 0.13), pale, x * 1.2, 0.065, z) }
        }
        add(pet, rod(0.088, 0.025), rgb(229, 72, 77), 0, 0.235, 0.09).eulerAngles.x = .pi / 3
        let joint = SCNNode(); joint.position = SCNVector3(0, 0.2, -0.13); pet.addChildNode(joint)
        add(joint, pill(0.026, dog ? 0.14 : 0.24), fur, 0, dog ? 0.05 : 0.1, -0.03).eulerAngles.x = -0.5
        return joint
    }

    private mutating func wheel(_ parent: SCNNode, _ x: CGFloat, _ z: CGFloat, _ r: CGFloat) {
        let w = SCNNode(); w.position = SCNVector3(x, r, z); parent.addChildNode(w)
        add(w, rod(r, 0.085), rgb(35, 35, 38), 0, 0, 0).eulerAngles.z = .pi / 2
        add(w, rod(r * 0.58, 0.095), rgb(205, 210, 218), 0, 0, 0, shine: 0.9).eulerAngles.z = .pi / 2
        for i in 0..<3 {
            add(w, box(0.1, r * 1.05, 0.018), rgb(120, 126, 138), 0, 0, 0).eulerAngles.x = CGFloat(i) * .pi / 3
        }
        wheels.append(w)
    }

    private mutating func makeCar() -> SCNNode {
        let car = SCNNode()
        let red = rgb(232, 70, 58), chrome = rgb(215, 220, 228), glass = rgb(150, 205, 235)
        add(car, box(0.54, 0.17, 0.98, 0.45), red, 0, 0.22, 0, shine: 0.9)
        add(car, box(0.5, 0.09, 0.32, 0.5), red, 0, 0.31, 0.3, shine: 0.9)
        add(car, box(0.48, 0.1, 0.22, 0.5), red, 0, 0.31, -0.36, shine: 0.9)
        add(car, box(0.55, 0.035, 0.8), chrome, 0, 0.16, 0, shine: 1)
        let screen = add(car, box(0.46, 0.17, 0.022), glass, 0, 0.43, 0.17, shine: 1)
        screen.eulerAngles.x = -0.45; screen.opacity = 0.6
        add(car, box(0.42, 0.13, 0.09), rgb(120, 72, 50), 0, 0.36, -0.24)
        add(car, SCNTorus(ringRadius: 0.06, pipeRadius: 0.012), .black, -0.1, 0.38, 0.11).eulerAngles.x = 1.1
        for x: CGFloat in [-0.17, 0.17] {
            add(car, ballShape(0.045), rgb(255, 240, 180), x, 0.24, 0.485, shine: 1)
            add(car, box(0.09, 0.045, 0.02), rgb(160, 20, 30), x, 0.25, -0.495)
            add(car, box(0.07, 0.05, 0.035), red, x * 1.75, 0.37, 0.19)
        }
        add(car, box(0.16, 0.05, 0.015), .white, 0, 0.19, -0.497)
        add(car, box(0.5, 0.05, 0.05), chrome, 0, 0.17, 0.49, shine: 1)
        for x: CGFloat in [-0.28, 0.28] {
            for z: CGFloat in [-0.31, 0.31] { wheel(car, x, z, 0.12) }
        }
        return car
    }

    private mutating func makeTrain() -> SCNNode {
        let train = SCNNode()
        let body = rgb(244, 246, 250), blue = rgb(36, 92, 200), glass = rgb(45, 62, 92)
        for i in 0..<4 {
            let z = CGFloat(i) * -0.76
            add(train, box(0.38, 0.33, 0.72, 0.3), body, 0, 0.29, z, shine: 0.8)
            add(train, box(0.385, 0.055, 0.7), blue, 0, 0.22, z)
            add(train, box(0.3, 0.035, 0.6), rgb(150, 158, 172), 0, 0.47, z)
            for k in 0..<4 {
                add(train, box(0.392, 0.085, 0.1, 0.3), glass, 0, 0.345, z - 0.23 + CGFloat(k) * 0.153, shine: 1)
            }
            if i > 0 { add(train, box(0.26, 0.24, 0.08), rgb(70, 74, 84), 0, 0.28, z + 0.38) }
            for dz: CGFloat in [-0.23, 0.23] {
                add(train, box(0.3, 0.07, 0.17), rgb(60, 62, 70), 0, 0.1, z + dz)
                for x: CGFloat in [-0.16, 0.16] { wheel(train, x, z + dz, 0.065) }
            }
        }
        add(train, ballShape(0.19), body, 0, 0.26, 0.36, shine: 0.9).scale = SCNVector3(1, 0.82, 1.7)
        add(train, ballShape(0.11), glass, 0, 0.36, 0.5, shine: 1).scale = SCNVector3(1.1, 0.6, 1.3)
        for x: CGFloat in [-0.09, 0.09] { add(train, ballShape(0.028), rgb(255, 238, 170), x, 0.2, 0.645) }
        train.position.y = -0.035  // 车轮底部对齐地面
        return train
    }

    private func makePlane() -> SCNNode {
        let plane = SCNNode()
        let body = rgb(246, 248, 252), red = rgb(232, 70, 58), glass = rgb(50, 80, 125)
        add(plane, pill(0.15, 1.25), body, 0, 0.24, 0, shine: 0.9).eulerAngles.x = .pi / 2
        add(plane, ballShape(0.085), glass, 0, 0.3, 0.52, shine: 1).scale = SCNVector3(1.15, 0.6, 1)
        for side: CGFloat in [-1, 1] {
            add(plane, box(0.72, 0.03, 0.24, 0.5), body, side * 0.45, 0.2, -0.04).eulerAngles.y = side * 0.38
            add(plane, box(0.1, 0.035, 0.14, 0.5), red, side * 0.8, 0.22, -0.18)
            add(plane, pill(0.06, 0.24), rgb(190, 196, 208), side * 0.34, 0.13, 0.06, shine: 1).eulerAngles.x = .pi / 2
            add(plane, SCNTorus(ringRadius: 0.052, pipeRadius: 0.014), red, side * 0.34, 0.13, 0.18).eulerAngles.x = .pi / 2
            add(plane, box(0.28, 0.025, 0.14, 0.5), red, side * 0.18, 0.28, -0.55).eulerAngles.y = side * 0.35
            for k in 0..<6 { add(plane, ballShape(0.022), glass, side * 0.147, 0.28, 0.3 - CGFloat(k) * 0.1) }
        }
        add(plane, box(0.035, 0.32, 0.2, 0.5), red, 0, 0.46, -0.56).eulerAngles.x = -0.4
        return plane
    }

    func show(_ mode: String?, phase: Double, bank: CGFloat) {
        root.position.y = mode == "car" ? abs(CGFloat(sin(phase * 1.6))) * 0.03 : mode == "plane" ? CGFloat(sin(phase * 0.35)) * 0.05 : 0
        root.eulerAngles.z = mode == "plane" ? max(-0.5, min(0.5, -bank * 2)) : mode == "train" ? CGFloat(sin(phase)) * 0.012 : 0
        let seat: [String: (CGFloat, CGFloat)] = ["car": (0.16, -0.09), "train": (0.22, -0.03), "plane": (0.18, -0.09)]
        let at = mode.flatMap { seat[$0] } ?? (0, 0)
        person.position = SCNVector3(0, at.0, at.1)
        let seated: CGFloat = mode == nil ? 1 : 0.75
        person.scale = SCNVector3(seated, seated, seated)
        for (k, r) in rides { r.isHidden = k != mode }
        for w in wheels { w.eulerAngles.x = CGFloat(phase * 1.4) }
        tail?.eulerAngles.y = CGFloat(sin(phase * 1.3)) * 0.6
        for (i, l) in limbs.enumerated() {
            l.eulerAngles.z = i == 2 ? 0.16 : i == 3 ? -0.16 : 0
            l.eulerAngles.x = mode == nil ? CGFloat(sin(phase)) * 0.2 : i < 2 ? -1.35 : -0.9
        }
        if mode == "train" || mode == nil {
            limbs[3].eulerAngles.x = 0
            limbs[3].eulerAngles.z = -2.5 - CGFloat(sin(phase * 0.5)) * 0.35
        }
    }
}

// 按城市类型生成地标
func landmark(_ type: String) -> SCNNode {
    let n = SCNNode()
    let red = rgb(196, 58, 46), gold = rgb(240, 178, 60), stone = rgb(206, 180, 140), green = rgb(66, 154, 80)
    let white = rgb(248, 244, 236), dark = rgb(70, 45, 35), teal = rgb(38, 150, 150)
    switch type {
    case "pagoda":
        add(n, rod(0.34, 0.09), stone, 0, 0.045, 0)
        for i in 0..<5 {
            let w = 0.34 - CGFloat(i) * 0.042, y = 0.09 + CGFloat(i) * 0.19
            add(n, box(w, 0.13, w * 0.7, 0.05), red, 0, y + 0.065, 0)
            add(n, box(0.05, 0.08, w * 0.72), dark, 0, y + 0.05, 0)
            roof(n, w * 1.85, 0.085, teal, y + 0.12)
        }
        add(n, rod(0.012, 0.22), gold, 0, 1.14, 0)
        for i in 0..<3 { add(n, ballShape(0.04 - CGFloat(i) * 0.01), gold, 0, 1.11 + CGFloat(i) * 0.06, 0, shine: 1) }
    case "gate":
        add(n, box(0.95, 0.3, 0.45, 0.05), red, 0, 0.15, 0)
        add(n, box(1.02, 0.05, 0.52), white, 0, 0.32, 0)
        for x: CGFloat in [-0.27, 0, 0.27] {
            add(n, box(0.13, 0.17, 0.47, 0.05), dark, x, 0.085, 0)
            add(n, rod(0.065, 0.47), dark, x, 0.17, 0).eulerAngles.x = .pi / 2
        }
        for k in 0..<7 { add(n, rod(0.018, 0.2), red, -0.3 + CGFloat(k) * 0.1, 0.45, 0.14) }
        add(n, box(0.62, 0.2, 0.24), rgb(150, 40, 35), 0, 0.45, 0)
        roof(n, 1.0, 0.16, gold, 0.54)
        add(n, box(0.45, 0.15, 0.22), red, 0, 0.73, 0)
        roof(n, 0.8, 0.19, gold, 0.79)
    case "mount":
        n.addChildNode(peak(0.42, 0.85, 3))
        let small = peak(0.3, 0.55, 8); small.position = SCNVector3(-0.36, 0, 0.14); n.addChildNode(small)
        for x: CGFloat in [-0.1, 0.28, 0.4] { add(n, SCNCone(topRadius: 0, bottomRadius: 0.07, height: 0.2), green, x, 0.1, 0.33) }
    case "tower", "canton":
        add(n, rod(0.24, 0.07), stone, 0, 0.035, 0)
        for i in 0..<10 {
            let a = CGFloat(i) * .pi / 5, b = a + 2.1
            if let s = tube(SCNVector3(cos(a) * 0.17, 0.07, sin(a) * 0.17), SCNVector3(cos(b) * 0.1, 1.15, sin(b) * 0.1), 0.01, rgb(160, 175, 195)) { n.addChildNode(s) }
        }
        add(n, rod(0.03, 1.15), white, 0, 0.64, 0)
        for (y, r) in [(CGFloat(0.42), CGFloat(0.15)), (0.95, 0.11)] {
            add(n, ballShape(r), red, 0, y, 0, shine: 1)
            add(n, SCNTorus(ringRadius: r * 1.1, pipeRadius: 0.012), white, 0, y, 0)
        }
        add(n, rod(0.009, 0.45), rgb(190, 195, 205), 0, 1.4, 0)
        add(n, ballShape(0.03), red, 0, 1.63, 0)
    case "palm":
        add(n, rod(0.36, 0.05), rgb(245, 214, 150), 0, 0.025, 0)
        for (x, h, lean) in [(CGFloat(-0.1), CGFloat(0.72), CGFloat(0.14)), (0.18, 0.52, -0.2)] {
            let tree = SCNNode(); tree.position.x = x; tree.eulerAngles.z = lean; n.addChildNode(tree)
            for k in 0..<8 { add(tree, rod(0.042 - CGFloat(k) * 0.002, h / 8 * 0.92), rgb(150, 105, 60), 0, h / 16 + CGFloat(k) * h / 8, 0) }
            for i in 0..<8 {
                let leaf = SCNNode(); leaf.position.y = h
                leaf.eulerAngles = SCNVector3(0, CGFloat(i) * .pi / 4, 0)
                add(leaf, ballShape(0.1), green, 0.1, 0.01, 0).scale = SCNVector3(1.3, 0.14, 0.42)
                let tip = add(leaf, ballShape(0.08), rgb(90, 180, 90), 0.27, -0.05, 0)
                tip.scale = SCNVector3(1.2, 0.12, 0.3); tip.eulerAngles.z = -0.55
                tree.addChildNode(leaf)
            }
            for i in 0..<3 { add(tree, ballShape(0.04), dark, cos(CGFloat(i) * 2.1) * 0.05, h - 0.05, sin(CGFloat(i) * 2.1) * 0.05) }
        }
    case "ferris":
        let wheel = SCNNode(); wheel.position.y = 0.66; n.addChildNode(wheel)
        for r: CGFloat in [0.48, 0.4] { add(wheel, SCNTorus(ringRadius: r, pipeRadius: 0.014), white, 0, 0, 0).eulerAngles.x = .pi / 2 }
        for i in 0..<12 {
            let a = CGFloat(i) * .pi / 6
            add(wheel, box(0.012, 0.96, 0.012), rgb(200, 205, 215), 0, 0, 0).eulerAngles.z = a
            let cabin = add(wheel, box(0.09, 0.09, 0.09, 0.4), [red, gold, teal][i % 3], cos(a) * 0.48, sin(a) * 0.48, 0.03, shine: 0.8)
            cabin.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: -.pi * 2, duration: 14)))
        }
        add(wheel, ballShape(0.06), red, 0, 0, 0)
        wheel.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: .pi * 2, duration: 14)))
        for x: CGFloat in [-0.18, 0.18] { add(n, rod(0.022, 0.72), white, x, 0.33, -0.05).eulerAngles.z = x * 2.7 }
    case "panda":
        add(n, pill(0.22, 0.5), white, 0, 0.26, 0)
        add(n, ballShape(0.26), white, 0, 0.66, 0.02)
        for x: CGFloat in [-1, 1] {
            add(n, ballShape(0.085), .black, x * 0.18, 0.87, 0)
            add(n, ballShape(0.068), .black, x * 0.095, 0.68, 0.225).scale = SCNVector3(0.85, 1.15, 0.6)
            add(n, ballShape(0.024), .white, x * 0.09, 0.69, 0.27)
            add(n, ballShape(0.013), .black, x * 0.085, 0.69, 0.292)
            add(n, pill(0.075, 0.3), .black, x * 0.22, 0.34, 0.08).eulerAngles.z = x * 0.6
            add(n, ballShape(0.1), .black, x * 0.15, 0.09, 0.14)
        }
        add(n, ballShape(0.035), .black, 0, 0.6, 0.27)
        add(n, rod(0.022, 0.8), rgb(110, 180, 70), 0.36, 0.4, 0.1).eulerAngles.z = -0.15
    case "dome":
        add(n, box(0.66, 0.3, 0.5, 0.05), white, 0, 0.15, 0)
        for x: CGFloat in [-0.2, 0, 0.2] { add(n, pill(0.055, 0.2), teal, x, 0.1, 0.235).scale = SCNVector3(1, 1, 0.3) }
        add(n, rod(0.21, 0.1), stone, 0, 0.35, 0)
        add(n, ballShape(0.22), teal, 0, 0.45, 0, shine: 0.9)
        add(n, SCNCone(topRadius: 0, bottomRadius: 0.07, height: 0.18), teal, 0, 0.73, 0)
        add(n, ballShape(0.028), gold, 0, 0.84, 0, shine: 1)
        for x: CGFloat in [-0.38, 0.38] {
            add(n, rod(0.05, 0.72), white, x, 0.36, 0)
            add(n, rod(0.07, 0.035), stone, x, 0.58, 0)
            add(n, ballShape(0.062), teal, x, 0.75, 0)
            add(n, rod(0.006, 0.12), gold, x, 0.85, 0)
        }
    case "lake":
        add(n, rod(0.52, 0.03), rgb(96, 180, 214), 0, 0.02, 0, shine: 1)
        add(n, SCNTorus(ringRadius: 0.53, pipeRadius: 0.025), stone, 0, 0.03, 0)
        for x: CGFloat in [-0.09, 0.09] { for z: CGFloat in [-0.09, 0.09] { add(n, rod(0.016, 0.24), red, x, 0.15, z) } }
        roof(n, 0.42, 0.13, teal, 0.26)
        for i in 0..<5 {
            let a = CGFloat(i) * 1.9 + 0.6
            add(n, rod(0.055, 0.008), green, cos(a) * 0.34, 0.042, sin(a) * 0.34)
            add(n, ballShape(0.03), rgb(245, 150, 185), cos(a) * 0.34, 0.065, sin(a) * 0.34)
        }
    case "wall":
        for i in 0..<5 {
            let x = -0.5 + CGFloat(i) * 0.25, y = CGFloat([0, 0.07, 0.12, 0.06, 0.02][i])
            add(n, box(0.28, 0.17 + y, 0.17, 0.05), stone, x, (0.17 + y) / 2, 0)
            for k in 0..<3 { add(n, box(0.045, 0.05, 0.19, 0.05), stone, x - 0.09 + CGFloat(k) * 0.09, 0.195 + y, 0) }
        }
        for x: CGFloat in [-0.5, 0.25] {
            add(n, box(0.24, 0.42, 0.26, 0.05), rgb(190, 162, 122), x, 0.26, 0)
            add(n, box(0.07, 0.1, 0.28), dark, x, 0.36, 0)
            roof(n, 0.4, 0.11, red, 0.47)
        }
    default:
        add(n, rod(0.3, 0.04), stone, 0, 0.02, 0)
        for (x, h, c) in [(CGFloat(-0.15), CGFloat(0.42), teal), (0.04, 0.68, rgb(90, 130, 190)), (0.21, 0.32, gold)] {
            add(n, box(0.15, h, 0.15, 0.12), c, x, h / 2, 0, shine: 0.8)
            for k in 1..<Int(h / 0.1) { add(n, box(0.155, 0.022, 0.155), white, x, CGFloat(k) * 0.1, 0) }
        }
    }
    return n
}

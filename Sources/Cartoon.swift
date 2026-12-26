import SceneKit

// 会动的卡通点缀：熊猫、绵羊、骆驼、牦牛、热气球、鲸鱼、风车
private func ball(_ r: CGFloat) -> SCNSphere { let s = SCNSphere(radius: r); s.segmentCount = 20; return s }

private func hop(_ n: SCNNode, _ height: CGFloat, _ time: Double) {
    n.runAction(.repeatForever(.sequence([.wait(duration: time), .moveBy(x: 0, y: height, z: 0, duration: 0.25),
                                          .moveBy(x: 0, y: -height, z: 0, duration: 0.25), .wait(duration: 1.2)])))
}

private func animal(_ fur: NSColor, _ face: NSColor, humps: Int, neck: CGFloat, horns: Bool, fluffy: Bool) -> SCNNode {
    let n = SCNNode()
    add(n, SCNCapsule(capRadius: 0.2, height: 0.68), fur, 0, 0.38, 0).eulerAngles.x = .pi / 2
    if fluffy {
        for i in 0..<9 {
            let a = CGFloat(i) * 0.7
            add(n, ball(0.13), fur, cos(a) * 0.12, 0.46 + abs(sin(a)) * 0.08, CGFloat(i % 3 - 1) * 0.18)
        }
    }
    for i in 0..<humps { add(n, ball(0.15), fur, 0, 0.55, CGFloat(i) * -0.25 + 0.1).scale = SCNVector3(0.8, 1.15, 0.8) }
    for x: CGFloat in [-0.11, 0.11] { for z: CGFloat in [-0.2, 0.2] { add(n, SCNCapsule(capRadius: 0.05, height: 0.3), face, x, 0.14, z) } }
    if neck > 0 { add(n, SCNCapsule(capRadius: 0.08, height: neck + 0.16), fur, 0, 0.45 + neck / 2, 0.34).eulerAngles.x = 0.35 }
    let y = 0.52 + neck, z = 0.38 + neck * 0.3
    add(n, ball(0.16), face, 0, y, z)
    for x: CGFloat in [-0.065, 0.065] {
        add(n, ball(0.04), .white, x, y + 0.04, z + 0.13)
        add(n, ball(0.022), .black, x, y + 0.04, z + 0.165)
        add(n, ball(0.028), rgb(250, 140, 140), x * 1.6, y - 0.04, z + 0.12).scale = SCNVector3(1, 0.6, 0.4)
        if horns { add(n, SCNCone(topRadius: 0, bottomRadius: 0.035, height: 0.18), rgb(240, 225, 190), x * 1.9, y + 0.17, z).eulerAngles.z = -x * 6 }
        else { add(n, ball(0.05), face, x * 2.4, y + 0.08, z - 0.03).scale = SCNVector3(1.3, 0.7, 0.6) }
    }
    return n
}

private func balloon(_ color: Int) -> SCNNode {
    let n = SCNNode()
    add(n, ball(0.42), hex(color), 0, 1.1, 0, shine: 0.7).scale = SCNVector3(1, 1.15, 1)
    for r: CGFloat in [0.425, 0.3] { add(n, SCNTorus(ringRadius: r, pipeRadius: 0.025), .white, 0, r > 0.4 ? 1.1 : 0.76, 0) }
    add(n, SCNBox(width: 0.2, height: 0.16, length: 0.2, chamferRadius: 0.04), rgb(150, 100, 60), 0, 0.3, 0)
    for x: CGFloat in [-0.08, 0.08] { add(n, SCNCylinder(radius: 0.006, height: 0.42), rgb(90, 70, 50), x, 0.55, 0) }
    n.runAction(.repeatForever(.sequence([.moveBy(x: 0.5, y: 0.45, z: 0, duration: 5), .moveBy(x: -0.5, y: -0.45, z: 0, duration: 5)])))
    return n
}

private func whale() -> SCNNode {
    let n = SCNNode(), blue = rgb(70, 130, 210)
    add(n, ball(0.34), blue, 0, 0.12, 0).scale = SCNVector3(1.35, 0.85, 1)
    add(n, ball(0.28), .white, 0.06, 0.04, 0.02).scale = SCNVector3(1.35, 0.65, 1.05)
    add(n, SCNCapsule(capRadius: 0.08, height: 0.36), blue, -0.48, 0.2, 0).eulerAngles.z = 1.1
    for z: CGFloat in [-0.12, 0.12] { add(n, ball(0.11), blue, -0.64, 0.33, z).scale = SCNVector3(0.9, 0.3, 1.2) }
    add(n, ball(0.035), .black, 0.3, 0.2, 0.28)
    for i in 0..<5 {
        let drop = add(n, ball(0.045), rgb(215, 240, 255), 0.1 + CGFloat(i - 2) * 0.07, 0.55 + CGFloat(2 - abs(i - 2)) * 0.1, 0)
        drop.runAction(.repeatForever(.sequence([.fadeOpacity(to: 0.1, duration: 0.7), .fadeOpacity(to: 1, duration: 0.5)])))
    }
    hop(n, 0.18, 2)
    return n
}

private func windmill() -> SCNNode {
    let n = SCNNode()
    add(n, SCNCone(topRadius: 0.035, bottomRadius: 0.07, height: 0.8), .white, 0, 0.4, 0)
    let rotor = SCNNode(); rotor.position = SCNVector3(0, 0.8, 0.07); n.addChildNode(rotor)
    for i in 0..<3 {
        let arm = SCNNode(); arm.eulerAngles.z = CGFloat(i) * .pi * 2 / 3; rotor.addChildNode(arm)
        add(arm, SCNBox(width: 0.07, height: 0.42, length: 0.015, chamferRadius: 0.007), .white, 0, 0.21, 0)
    }
    add(rotor, ball(0.05), rgb(232, 70, 58), 0, 0, 0)
    rotor.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: -.pi * 2, duration: 4)))
    return n
}

func cartoonNode() -> SCNNode {
    let root = SCNNode()
    root.name = "toys"
    func place(_ n: SCNNode, _ lng: Double, _ lat: Double, _ turn: CGFloat = 0, lift: Double = 0) {
        let holder = SCNNode()
        holder.position = point(lng, lat, lift: lift)
        n.eulerAngles.y = turn
        holder.addChildNode(n)
        root.addChildNode(holder)
    }
    for (lng, lat) in [(102.3, 31.6), (105.2, 32.8)] {
        let panda = landmark("panda"); hop(panda, 0.25, 1.5); place(panda, lng, lat)
    }
    for (lng, lat, t) in [(112.0, 43.0, 0.6), (116.5, 45.0, -0.8), (84.5, 43.8, 0.4)] {
        let sheep = animal(rgb(252, 250, 244), rgb(92, 72, 66), humps: 0, neck: 0, horns: false, fluffy: true)
        hop(sheep, 0.2, 0.8); place(sheep, lng, lat, CGFloat(t))
    }
    for (lng, lat) in [(82.5, 39.2), (86.0, 39.6), (101.5, 41.3)] {
        let camel = animal(rgb(214, 160, 92), rgb(198, 142, 80), humps: 2, neck: 0.3, horns: false, fluffy: false)
        hop(camel, 0.12, 2.4); place(camel, lng, lat, 1.2)
    }
    for (lng, lat) in [(88.5, 32.5), (93.5, 33.8)] {
        let yak = animal(rgb(70, 56, 52), rgb(110, 88, 78), humps: 1, neck: 0, horns: true, fluffy: true)
        hop(yak, 0.14, 1.9); place(yak, lng, lat, -0.5)
    }
    for (i, q) in [(95.0, 40.5), (110.0, 26.0), (124.0, 45.0), (104.0, 23.5), (118.5, 33.0)].enumerated() {
        place(balloon([0xf2545b, 0xffb000, 0x3fa7ff, 0x8a5cf6, 0x2fbf71][i]), q.0, q.1, 0, lift: 0.9)
    }
    for (lng, lat) in [(124.5, 30.5), (115.0, 18.5), (131.0, 36.5)] { place(whale(), lng, lat, 0.3) }
    for (lng, lat) in [(89.0, 43.0), (97.0, 40.0), (114.5, 41.3), (121.0, 34.0)] { place(windmill(), lng, lat) }
    return root
}

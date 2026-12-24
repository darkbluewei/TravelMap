import SceneKit

// 岩石山峰：带起伏的岩体和雪顶
func peak(_ radius: CGFloat, _ height: CGFloat, _ seed: Int) -> SCNNode {
    let rows = 9, sides = 20
    var v: [SCNVector3] = [], rock: [Int32] = [], snow: [Int32] = []
    for j in 0...rows {
        let t = CGFloat(j) / CGFloat(rows)
        for i in 0..<sides {
            let a = CGFloat(i) / CGFloat(sides) * 2 * .pi
            let noise = 1 + 0.22 * sin(a * 3 + CGFloat(seed)) + 0.13 * sin(a * 7 + CGFloat(j) * 1.7 + CGFloat(seed))
            let r = radius * pow(1 - t, 1.25) * noise
            v.append(SCNVector3(cos(a) * r, height * t, sin(a) * r))
        }
    }
    for j in 0..<rows {
        for i in 0..<sides {
            let a = Int32(j * sides + i), b = Int32(j * sides + (i + 1) % sides)
            let c = a + Int32(sides), d = b + Int32(sides)
            if j >= rows * 2 / 3 { snow += [a, c, b, b, c, d] } else { rock += [a, c, b, b, c, d] }
        }
    }
    let g = SCNGeometry(sources: [SCNGeometrySource(vertices: v)],
        elements: [SCNGeometryElement(indices: rock, primitiveType: .triangles), SCNGeometryElement(indices: snow, primitiveType: .triangles)])
    g.materials = [mat(hex(0x8fa58c), shine: 0.05), mat(hex(0xf6f8fa))]
    g.materials.forEach { $0.isDoubleSided = true; $0.lightingModel = .lambert }
    return SCNNode(geometry: g)
}

// 云、帆船、飞鸟
func ambienceNode() -> SCNNode {
    let root = SCNNode()
    var seed = 77
    func rnd() -> CGFloat { seed = seed * 16807 % 2147483647; return CGFloat(seed) / 2147483647 }
    for _ in 0..<22 {
        let cloud = SCNNode()
        for k in 0..<6 {
            let s = SCNSphere(radius: 0.35 + rnd() * 0.35)
            s.segmentCount = 16
            let puff = add(cloud, s, .white, CGFloat(k) * 0.45 - 1.1, rnd() * 0.2, rnd() * 0.5)
            puff.scale = SCNVector3(1, 0.55, 0.8)
        }
        cloud.opacity = 0.62
        cloud.castsShadow = false
        cloud.position = SCNVector3(rnd() * 66 - 34, 5 + rnd() * 2, rnd() * 34 - 16)
        let span = 5 + rnd() * 5
        cloud.runAction(.repeatForever(.sequence([.moveBy(x: span, y: 0, z: 0, duration: 60), .moveBy(x: -span, y: 0, z: 0, duration: 60)])))
        root.addChildNode(cloud)
    }
    let sea: [(Double, Double)] = [(123, 37), (124.5, 33), (124, 29), (122, 24.5), (118, 21), (113, 19), (108, 18), (130, 35), (129, 27), (135, 39)]
    for (i, q) in sea.enumerated() {
        let boat = SCNNode()
        add(boat, SCNBox(width: 0.18, height: 0.11, length: 0.5, chamferRadius: 0.05), hex(i % 2 == 0 ? 0xb5523b : 0x3f6f9e), 0, 0.06, 0)
        add(boat, SCNCylinder(radius: 0.012, height: 0.55), hex(0x6b4a2f), 0, 0.37, 0)
        add(boat, SCNPyramid(width: 0.02, height: 0.4, length: 0.3), .white, 0, 0.18, 0.04)
        add(boat, SCNBox(width: 0.22, height: 0.004, length: 0.7, chamferRadius: 0), .white, 0, 0.01, -0.45).opacity = 0.45
        boat.position = SCNVector3((q.0 - 105) * 0.85, 0.03, 35 - q.1)
        boat.eulerAngles.y = rnd() * 6
        boat.runAction(.repeatForever(.sequence([.moveBy(x: 0, y: 0.05, z: 0, duration: 1.2), .moveBy(x: 0, y: -0.05, z: 0, duration: 1.2)])))
        root.addChildNode(boat)
    }
    for _ in 0..<7 {
        let flock = SCNNode()
        for k in 0..<5 {
            let bird = SCNNode()
            bird.position = SCNVector3(1.2 - CGFloat(k % 3) * 0.2, CGFloat(k) * 0.03, CGFloat(k) * 0.22 - 0.4)
            for side: CGFloat in [-1, 1] {
                let joint = SCNNode()
                add(joint, SCNBox(width: 0.14, height: 0.012, length: 0.05, chamferRadius: 0.005), .white, side * 0.07, 0, 0)
                joint.runAction(.repeatForever(.sequence([.rotateTo(x: 0, y: 0, z: side * 0.6, duration: 0.35),
                                                          .rotateTo(x: 0, y: 0, z: -side * 0.3, duration: 0.35)])))
                bird.addChildNode(joint)
            }
            flock.addChildNode(bird)
        }
        flock.position = SCNVector3(rnd() * 50 - 25, 2 + rnd(), rnd() * 28 - 12)
        flock.runAction(.repeatForever(.rotateBy(x: 0, y: -.pi * 2, z: 0, duration: 24 + Double(rnd()) * 16)))
        root.addChildNode(flock)
    }
    return root
}

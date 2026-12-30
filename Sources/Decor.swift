import SceneKit

// 岩石山峰：带起伏的岩体和雪顶
func peak(_ radius: CGFloat, _ height: CGFloat, _ seed: Int) -> SCNNode {
    let rows = 9, sides = 20
    var v: [SCNVector3] = [], nor: [SCNVector3] = [], colors: [Float] = [], idx: [Int32] = []
    for j in 0...rows {
        let t = CGFloat(j) / CGFloat(rows)
        for i in 0..<sides {
            let a = CGFloat(i) / CGFloat(sides) * 2 * .pi
            let noise = 1 + 0.14 * sin(a * 3 + CGFloat(seed)) + 0.07 * sin(a * 5 + CGFloat(j) * 0.9 + CGFloat(seed))
            let r = radius * pow(1 - t, 1.3) * noise
            v.append(SCNVector3(cos(a) * r, height * t, sin(a) * r))
            let len = sqrt(height * height + radius * radius)
            nor.append(SCNVector3(cos(a) * height / len, radius / len, sin(a) * height / len))
            let edge = 0.62 + 0.08 * Float(sin(Double(a) * 5 + Double(seed)))
            colors += Float(t) > edge ? [0.99, 0.96, 0.92] : Float(t) > 0.32 ? [0.72, 0.70, 0.66] : [0.62, 0.72, 0.52]
        }
    }
    for j in 0..<rows {
        for i in 0..<sides {
            let a = Int32(j * sides + i), b = Int32(j * sides + (i + 1) % sides)
            let c = a + Int32(sides), d = b + Int32(sides)
            idx += [a, c, b, b, c, d]
        }
    }
    let paint = SCNGeometrySource(data: colors.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: .color,
        vectorCount: v.count, usesFloatComponents: true, componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
    let g = SCNGeometry(sources: [SCNGeometrySource(vertices: v), SCNGeometrySource(normals: nor), paint],
                        elements: [SCNGeometryElement(indices: idx, primitiveType: .triangles)])
    let m = mat(.white, shine: 0.05)
    m.isDoubleSided = true
    g.materials = [m]
    return SCNNode(geometry: g)
}

// 云、帆船、飞鸟
func ambienceNode() -> SCNNode {
    let root = SCNNode()
    var seed = 77
    func rnd() -> CGFloat { seed = seed * 16807 % 2147483647; return CGFloat(seed) / 2147483647 }
    let clouds = SCNNode(); clouds.name = "clouds"; root.addChildNode(clouds)
    let shapes = (0..<3).map { cloudImage(.white, 0.5, $0) }
    let shades = (0..<3).map { cloudImage(hex(0x34465a), 0.16, $0) }
    func flatMaterial(_ image: NSImage) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = image
        m.writesToDepthBuffer = false
        m.isDoubleSided = true
        return m
    }
    for i in 0..<16 {
        let w = 3 + rnd() * 3, group = SCNNode()
        let top = SCNPlane(width: w, height: w / 2)
        top.materials = [flatMaterial(shapes[i % 3])]
        let cloud = SCNNode(geometry: top)
        cloud.position.y = 6
        cloud.constraints = [SCNBillboardConstraint()]
        cloud.castsShadow = false
        let under = SCNPlane(width: w, height: w / 2)
        under.materials = [flatMaterial(shades[i % 3])]
        let shadow = SCNNode(geometry: under)
        shadow.position = SCNVector3(0.8, 3.35, -0.5)
        shadow.eulerAngles.x = -.pi / 2
        shadow.castsShadow = false
        shadow.renderingOrder = 20
        group.addChildNode(cloud); group.addChildNode(shadow)
        group.position = SCNVector3(rnd() * 66 - 34, 0, rnd() * 34 - 16)
        let span = 6 + rnd() * 6
        group.runAction(.repeatForever(.sequence([.moveBy(x: span, y: 0, z: 0, duration: 70), .moveBy(x: -span, y: 0, z: 0, duration: 70)])))
        clouds.addChildNode(group)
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

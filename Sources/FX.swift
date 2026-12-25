import SceneKit
import AppKit
import QuartzCore

// 程序生成的粒子贴图
func sprite(_ w: Int, _ h: Int, _ body: @escaping (CGRect) -> Void) -> NSImage {
    NSImage(size: NSSize(width: w, height: h), flipped: false) { r in body(r); return true }
}
let glowSprite = sprite(64, 64) { r in NSGradient(starting: .white, ending: NSColor.white.withAlphaComponent(0))?.draw(in: NSBezierPath(ovalIn: r), relativeCenterPosition: .zero) }
let paperSprite = sprite(32, 32) { _ in NSColor.white.setFill(); NSBezierPath(roundedRect: CGRect(x: 8, y: 2, width: 14, height: 28), xRadius: 3, yRadius: 3).fill() }
let petalSprite = sprite(32, 32) { _ in NSColor.white.setFill(); NSBezierPath(ovalIn: CGRect(x: 7, y: 2, width: 18, height: 28)).fill() }

// 粒子特效：礼花、彩纸、车尾烟尘、季节飘落
final class Effects {
    let root = SCNNode()
    private let trail = SCNNode(), weather = SCNNode()
    private let smoke = SCNParticleSystem()
    private var fall: SCNParticleSystem?
    private var idle: CGFloat = 0
    private var fallSize: CGFloat = 0

    init() {
        smoke.particleImage = glowSprite
        smoke.birthRate = 0
        smoke.particleLifeSpan = 1.3
        smoke.particleLifeSpanVariation = 0.4
        smoke.spreadingAngle = 30
        smoke.emittingDirection = SCNVector3(0, 1, 0)
        smoke.isLocal = false
        smoke.blendMode = .alpha
        let grow = CABasicAnimation(keyPath: nil)
        grow.fromValue = 0.6; grow.toValue = 0.0
        smoke.propertyControllers = [.opacity: SCNParticlePropertyController(animation: grow)]
        trail.addParticleSystem(smoke)
        root.addChildNode(trail); root.addChildNode(weather)
    }

    private func glowMaterial(_ color: NSColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = color
        m.writesToDepthBuffer = false
        return m
    }

    private func emit(_ system: SCNParticleSystem, at p: SCNVector3) {
        let n = SCNNode(); n.position = p
        n.addParticleSystem(system)
        root.addChildNode(n)
        n.runAction(.sequence([.wait(duration: 4), .removeFromParentNode()]))
    }

    private func oneShot(_ color: NSColor, _ count: CGFloat, _ image: NSImage, _ size: CGFloat) -> SCNParticleSystem {
        let s = SCNParticleSystem()
        s.loops = false
        s.emissionDuration = 0.12
        s.birthRate = count / 0.12
        s.particleImage = image
        s.particleColor = color
        s.particleSize = size
        s.particleSizeVariation = size * 0.4
        s.spreadingAngle = 180
        s.particleLifeSpanVariation = 0.5
        s.isLocal = false
        return s
    }

    func burst(_ p: SCNVector3, _ k: CGFloat) {
        let colors = [0xe8203f, 0xff8a00, 0x0a7cff, 0x12a84b, 0x8a35e8]
        // 地面扩散光圈
        for i in 0..<4 {
            let ring = SCNTorus(ringRadius: 0.5 * k, pipeRadius: 0.035 * k)
            ring.materials = [glowMaterial(hex(0xff5a2a))]
            let n = SCNNode(geometry: ring)
            n.position = SCNVector3(p.x, p.y + 0.06, p.z)
            n.scale = SCNVector3(0.2, 0.2, 0.2); n.opacity = 0; n.castsShadow = false
            root.addChildNode(n)
            n.runAction(.sequence([.wait(duration: Double(i) * 0.45), .fadeOpacity(to: 1, duration: 0.01),
                .group([.scale(to: 3.2, duration: 1.4), .fadeOut(duration: 1.4)]), .removeFromParentNode()]))
        }
        // 冲天光柱
        let column = SCNCylinder(radius: 0.22 * k, height: 3.6 * k)
        column.materials = [glowMaterial(hex(0xffb020))]
        let beam = SCNNode(geometry: column)
        beam.position = SCNVector3(p.x, p.y + 1.8 * k, p.z); beam.opacity = 0; beam.castsShadow = false
        root.addChildNode(beam)
        beam.runAction(.sequence([.fadeOpacity(to: 0.45, duration: 0.25), .wait(duration: 0.5), .fadeOut(duration: 1.1), .removeFromParentNode()]))
        // 三朵升空礼花（叠加发光）
        for i in 0..<3 {
            let s = oneShot(hex(colors[(i * 2) % 5]), 320, glowSprite, 0.14 * k)
            s.particleVelocity = 1.9 * k
            s.particleVelocityVariation = 0.5 * k
            s.particleLifeSpan = 1.5
            s.isAffectedByGravity = false
            s.acceleration = SCNVector3(0, -1.1 * k, 0)
            s.dampingFactor = 1.2
            s.blendMode = .alpha
            let at = SCNVector3(p.x + CGFloat(i - 1) * 1.3 * k, p.y + (2.0 + CGFloat(i % 2) * 0.6) * k, p.z - 0.6 * k)
            root.runAction(.sequence([.wait(duration: Double(i) * 0.35), .run { [weak self] _ in self?.emit(s, at: at) }]))
        }
        // 飘落彩纸
        for c in colors {
            let s = oneShot(hex(c), 40, paperSprite, 0.11 * k)
            s.emittingDirection = SCNVector3(0, 1, 0)
            s.spreadingAngle = 55
            s.particleVelocity = 3.2 * k
            s.particleVelocityVariation = 1.2 * k
            s.particleLifeSpan = 2.4
            s.acceleration = SCNVector3(0, -3.2 * k, 0)
            s.dampingFactor = 0.8
            s.particleAngleVariation = 180
            s.particleAngularVelocity = 260
            s.particleAngularVelocityVariation = 200
            emit(s, at: SCNVector3(p.x, p.y + 0.9 * k, p.z))
        }
    }

    func puff(_ p: SCNVector3, _ k: CGFloat, _ mode: String) {
        trail.position = SCNVector3(p.x, p.y + 0.08 * k, p.z)
        smoke.particleColor = mode == "car" ? hex(0xa8763e) : mode == "train" ? hex(0x6f7f95) : hex(0x3d8bff)
        smoke.particleSize = (mode == "plane" ? 0.12 : 0.17) * k
        smoke.particleSizeVariation = 0.06 * k
        smoke.particleVelocity = mode == "plane" ? 0.02 : 0.3 * k
        smoke.particleLifeSpan = mode == "plane" ? 2.6 : 1.1
        smoke.birthRate = mode == "plane" ? 90 : 34
        idle = 0
    }

    func setSeason(_ q: Int) {
        weather.removeAllParticleSystems()
        fall = nil
        if q == 2 { return }
        let s = SCNParticleSystem()
        s.emitterShape = SCNBox(width: 18, height: 0.1, length: 14, chamferRadius: 0)
        s.birthLocation = .volume
        s.birthRate = q == 0 ? 90 : 26
        s.particleLifeSpan = 9
        s.warmupDuration = 8
        s.particleImage = q == 0 ? glowSprite : petalSprite
        s.particleColor = [NSColor.white, hex(0xffb7cc), .white, hex(0xd9772e)][q]
        s.emittingDirection = SCNVector3(0.25, -1, 0.1)
        s.spreadingAngle = 18
        s.particleVelocity = 0.6
        s.particleVelocityVariation = 0.25
        s.particleAngleVariation = 180
        s.particleAngularVelocity = q == 0 ? 0 : 90
        s.particleAngularVelocityVariation = 120
        fall = s; fallSize = q == 0 ? 0.055 : 0.085
        s.particleSize = fallSize
        s.particleSizeVariation = fallSize * 0.4
        weather.addParticleSystem(s)
    }

    func update(_ dt: CGFloat, around p: SCNVector3, scale k: CGFloat) {
        idle += dt
        if idle > 0.15 { smoke.birthRate = 0 }
        weather.position = SCNVector3(p.x, 5 * k, p.z)
        fall?.particleSize = fallSize * k
    }
}

// 河流：贴地的水面丝带，上游细、下游宽，水纹流动
private let waterImage = sprite(256, 64) { r in
    hex(0x79bfe3).setFill(); r.fill()
    var seed = 5
    func rnd() -> CGFloat { seed = seed * 16807 % 2147483647; return CGFloat(seed) / 2147483647 }
    for _ in 0..<70 {
        NSColor.white.withAlphaComponent(0.2 + rnd() * 0.45).setFill()
        NSBezierPath(roundedRect: CGRect(x: rnd() * 236, y: 8 + rnd() * 46, width: 6 + rnd() * 18, height: 1.6), xRadius: 1, yRadius: 1).fill()
    }
}

private func ribbon(_ pts: [(Double, Double)], _ from: Double, _ to: Double, _ lift: Double, _ material: SCNMaterial) -> SCNNode {
    var v: [SCNVector3] = [], uv: [CGPoint] = [], idx: [Int32] = []
    var length = 0.0
    for i in 0..<pts.count {
        let a = pts[max(0, i - 1)], b = pts[min(pts.count - 1, i + 1)]
        let dx = b.0 - a.0, dy = b.1 - a.1, d = max(0.0001, (dx * dx + dy * dy).squareRoot())
        if i > 0 { length += hypot(pts[i].0 - pts[i - 1].0, pts[i].1 - pts[i - 1].1) }
        let t = Double(i) / Double(pts.count - 1)
        let w = from + (to - from) * t
        let nx = -dy / d * w, ny = dx / d * w
        for (side, s) in [(1.0, 0.0), (-1.0, 1.0)] {
            v.append(point(pts[i].0 + nx * side, pts[i].1 + ny * side, lift: lift))
            uv.append(CGPoint(x: length * 0.55, y: s))
        }
        if i > 0 {
            let k = Int32(i * 2)
            idx += [k - 2, k - 1, k, k - 1, k + 1, k]
        }
    }
    let g = SCNGeometry(sources: [SCNGeometrySource(vertices: v), SCNGeometrySource(textureCoordinates: uv)],
                        elements: [SCNGeometryElement(indices: idx, primitiveType: .triangles)])
    g.materials = [material]
    let n = SCNNode(geometry: g)
    n.castsShadow = false
    return n
}

// 平滑插值并加入自然的蜿蜒
private func meander(_ p: [(Double, Double)]) -> [(Double, Double)] {
    var out: [(Double, Double)] = []
    for i in 0..<(p.count - 1) {
        let a = p[max(0, i - 1)], b = p[i], c = p[i + 1], d = p[min(p.count - 1, i + 2)]
        for k in 0..<24 {
            let t = Double(k) / 24, t2 = t * t, t3 = t2 * t
            func mix(_ w: Double, _ x: Double, _ y: Double, _ z: Double) -> Double {
                0.5 * (2 * x + (y - w) * t + (2 * w - 5 * x + 4 * y - z) * t2 + (3 * x - w - 3 * y + z) * t3)
            }
            let phase = (Double(i) + t) * 9
            let amp = 0.16 * sin(t * .pi)
            out.append((mix(a.0, b.0, c.0, d.0) + amp * sin(phase), mix(a.1, b.1, c.1, d.1) + amp * cos(phase * 1.3)))
        }
    }
    if let last = p.last { out.append(last) }
    return out
}

func riverNode() -> SCNNode {
    let root = SCNNode()
    let water = SCNMaterial()
    water.lightingModel = .constant
    water.diffuse.contents = waterImage
    water.diffuse.wrapS = .repeat
    water.isDoubleSided = true
    let flow = CABasicAnimation(keyPath: "contentsTransform")
    flow.fromValue = NSValue(scnMatrix4: SCNMatrix4Identity)
    flow.toValue = NSValue(scnMatrix4: SCNMatrix4MakeTranslation(-1, 0, 0))
    flow.duration = 3.5
    flow.repeatCount = .infinity
    water.diffuse.addAnimation(flow, forKey: "flow")
    let bank = SCNMaterial()
    bank.lightingModel = .constant
    bank.diffuse.contents = hex(0xeaf3e6)
    bank.transparency = 0.75
    bank.isDoubleSided = true
    for r in rings("rivers") {
        let line = meander(r.pts)
        root.addChildNode(ribbon(line, 0.04, 0.17, 0.028, bank))
        root.addChildNode(ribbon(line, 0.022, 0.11, 0.042, water))
    }
    return root
}

// 柔软的云朵贴图和它投在地上的影子
func cloudImage(_ color: NSColor, _ alpha: CGFloat, _ seed: Int) -> NSImage {
    sprite(512, 256) { _ in
        var s = seed * 97 + 13
        func rnd() -> CGFloat { s = s * 16807 % 2147483647; return CGFloat(s) / 2147483647 }
        for _ in 0..<38 {
            let x = 120 + rnd() * 270, r = 35 + rnd() * 55
            let y = 80 + rnd() * 60 * (1 - abs(x - 256) / 256)
            NSGradient(starting: color.withAlphaComponent(alpha), ending: color.withAlphaComponent(0))?
                .draw(in: NSBezierPath(ovalIn: CGRect(x: x - r, y: y - r * 0.8, width: r * 2, height: r * 1.6)), relativeCenterPosition: .zero)
        }
    }
}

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

    private func decal(_ side: CGFloat, _ draw: @escaping (NSRect) -> Void) -> SCNNode {
        let g = SCNPlane(width: side, height: side)
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = NSImage(size: NSSize(width: 256, height: 256), flipped: false) { r in draw(r); return true }
        m.writesToDepthBuffer = false
        m.readsFromDepthBuffer = false
        g.materials = [m]
        let n = SCNNode(geometry: g)
        n.castsShadow = false
        n.renderingOrder = 15
        return n
    }

    func burst(_ p: SCNVector3, _ k: CGFloat) {
        // 三圈柔和水波，由内向外扩散
        for i in 0..<3 {
            let ring = decal(2 * k) { r in
                let path = NSBezierPath(ovalIn: r.insetBy(dx: 14, dy: 14))
                hex(0xff9a62).withAlphaComponent(0.25).setStroke(); path.lineWidth = 24; path.stroke()
                NSColor.white.withAlphaComponent(0.95).setStroke(); path.lineWidth = 6; path.stroke()
            }
            ring.eulerAngles.x = -.pi / 2
            ring.position = SCNVector3(p.x, p.y + 0.07, p.z)
            ring.scale = SCNVector3(0.15, 0.15, 0.15); ring.opacity = 0
            root.addChildNode(ring)
            let grow = SCNAction.scale(to: 1.7, duration: 1.8)
            grow.timingMode = .easeOut
            ring.runAction(.sequence([.wait(duration: Double(i) * 0.4), .fadeOpacity(to: 0.9, duration: 0.1),
                .group([grow, .fadeOut(duration: 1.8)]), .removeFromParentNode()]))
        }
        // 定位针从空中落下，轻弹两下
        let pin = decal(0.9 * k) { _ in
            ("📍" as NSString).draw(at: NSPoint(x: 28, y: 14), withAttributes: [.font: NSFont.systemFont(ofSize: 200)])
        }
        pin.renderingOrder = 45
        let holder = SCNNode()
        holder.position = SCNVector3(p.x + 0.55 * k, p.y + 0.45 * k, p.z)
        holder.constraints = [SCNBillboardConstraint()]
        holder.addChildNode(pin)
        root.addChildNode(holder)
        pin.position.y = 2.2 * k; pin.opacity = 0
        func hop(_ dy: CGFloat, _ t: Double, _ mode: SCNActionTimingMode) -> SCNAction {
            let act = SCNAction.moveBy(x: 0, y: dy * k, z: 0, duration: t)
            act.timingMode = mode
            return act
        }
        pin.runAction(.sequence([.group([.fadeIn(duration: 0.15), hop(-2.2, 0.4, .easeIn)]),
            hop(0.45, 0.18, .easeOut), hop(-0.45, 0.18, .easeIn), hop(0.14, 0.1, .easeOut), hop(-0.14, 0.1, .easeIn),
            .wait(duration: 1.6), .fadeOut(duration: 0.5), .run { n in n.parent?.removeFromParentNode() }]))
        // 金色微光缓缓上升，花瓣飘落
        for (color, count, image, size, speed, fall) in [(0xffd36b, 46, glowSprite, 0.07, 0.8, 0.15),
                                                         (0xffb7c5, 28, paperSprite, 0.06, 1.3, -1.1)] {
            let s = oneShot(hex(color), CGFloat(count), image, CGFloat(size) * k)
            s.emittingDirection = SCNVector3(0, 1, 0)
            s.spreadingAngle = 65
            s.particleVelocity = CGFloat(speed) * k
            s.particleVelocityVariation = CGFloat(speed) * 0.5 * k
            s.particleLifeSpan = 2.2
            s.acceleration = SCNVector3(0, CGFloat(fall) * k, 0)
            s.dampingFactor = 0.9
            s.particleAngleVariation = 180
            s.particleAngularVelocity = 90
            let fade = CAKeyframeAnimation()
            fade.values = [0, 1, 1, 0]
            fade.keyTimes = [0, 0.15, 0.65, 1]
            s.propertyControllers = [.opacity: SCNParticlePropertyController(animation: fade)]
            emit(s, at: SCNVector3(p.x, p.y + 0.3 * k, p.z))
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
    bank.transparency = 0.45
    bank.isDoubleSided = true
    for r in rings("rivers") {
        let line = meander(r.pts)
        root.addChildNode(ribbon(line, 0.04, 0.17, 0.06, bank))
        root.addChildNode(ribbon(line, 0.022, 0.11, 0.08, water))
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

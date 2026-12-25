import SceneKit
import AppKit

let HGW = 390, HGH = 228
let heights: [UInt8] = {
    guard let u = Bundle.main.url(forResource: "height", withExtension: "bin"),
          let d = try? Data(contentsOf: u), d.count >= HGW * HGH else { return Array(repeating: 0, count: HGW * HGH) }
    var a = Array(d.prefix(HGW * HGH)).map { Int($0) }
    for _ in 0..<1 {
        let src = a
        for j in 1..<(HGH - 1) {
            for i in 1..<(HGW - 1) {
                var sum = 0
                for dj in -1...1 { for di in -1...1 { sum += src[(j + dj) * HGW + i + di] } }
                a[j * HGW + i] = sum / 9
            }
        }
    }
    // 在高海拔处叠加山脊纹理
    for j in 0..<HGH {
        for i in 0..<HGW {
            let k = j * HGW + i
            let x = Double(i), y = Double(j)
            let ridge = abs(sin(x * 0.55 + sin(y * 0.23) * 2.4)) * abs(cos(y * 0.47 + sin(x * 0.31) * 2))
            let amount = max(0, Double(a[k]) - 20) * 0.5
            a[k] = min(255, max(0, a[k] + Int((ridge - 0.4) * amount)))
        }
    }
    return a.map { UInt8($0) }
}()

func point(_ lng: Double, _ lat: Double, lift: Double = 0) -> SCNVector3 {
    var h = 0.0
    let fx = (lng - 72) / 65 * Double(HGW - 1), fy = (54 - lat) / 38 * Double(HGH - 1)
    if fx >= 0, fy >= 0, fx <= Double(HGW - 1), fy <= Double(HGH - 1) {
        h = Double(heights[Int(fy) * HGW + Int(fx)]) / 255 * 2.6
    }
    return SCNVector3((lng - 105) * 0.85, h + lift, 35 - lat)
}

func rgb(_ r: Int, _ g: Int, _ b: Int) -> NSColor {
    NSColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
}

// 地形贴图：高度分层设色 + 山体阴影 + 省界
private var textureCache: [Int: CGImage] = [:]
func seasonTexture(_ style: Int, _ q: Int) -> CGImage? {
    let key = style * 4 + (style == 0 ? q : 0)
    if let image = textureCache[key] { return image }
    let image = mapTexture(style, q)
    textureCache[key] = image
    return image
}

func mapTexture(_ style: Int, _ q: Int) -> CGImage? {
    let inkRamp: [(Double, [Double])] = [(0, [238, 230, 208]), (0.25, [216, 208, 188]), (0.55, [160, 156, 142]), (1, [80, 82, 78])]
    let toonRamp: [(Double, [Double])] = [(0, [178, 228, 150]), (0.15, [206, 234, 150]), (0.4, [252, 228, 150]), (0.7, [236, 188, 140]), (1, [255, 255, 255])]
    // 冬 春 夏 秋 四套地表配色
    let seasonColors: [[[Double]]] = [
        [[226, 232, 234], [232, 237, 240], [238, 240, 242], [228, 229, 232], [240, 243, 247], [255, 255, 255]],
        [[196, 230, 174], [210, 236, 180], [228, 236, 184], [226, 218, 184], [214, 202, 188], [248, 248, 246]],
        [[164, 208, 150], [184, 216, 154], [220, 222, 162], [224, 204, 160], [206, 186, 166], [244, 242, 238]],
        [[190, 208, 150], [214, 208, 146], [230, 196, 134], [206, 168, 128], [178, 158, 144], [236, 234, 232]]]
    let stops: [Double] = [0, 0.1, 0.25, 0.45, 0.7, 1]
    let terrainRamp: [(Double, [Double])] = stops.enumerated().map { ($0.element, seasonColors[q][$0.offset]) }
    let ramp = style == 1 ? inkRamp : style == 2 ? toonRamp : terrainRamp
    var px = [UInt8](repeating: 255, count: HGW * HGH * 4)
    for j in 0..<HGH {
        for i in 0..<HGW {
            let k = j * HGW + i
            let h = Double(heights[k]) / 255
            var n = 1
            while n < ramp.count - 1 && h > ramp[n].0 { n += 1 }
            let lo = ramp[n - 1], hi = ramp[n]
            let t = min(1, max(0, (h - lo.0) / (hi.0 - lo.0)))
            let nw = Int(heights[max(0, j - 1) * HGW + max(0, i - 1)])
            let shade = min(1.14, max(0.76, 1 + Double(Int(heights[k]) - nw) / 95))
            for c in 0..<3 {
                px[k * 4 + c] = UInt8(min(255, (lo.1[c] + (hi.1[c] - lo.1[c]) * t) * shade))
            }
        }
    }
    let space = CGColorSpaceCreateDeviceRGB()
    let info = CGImageAlphaInfo.premultipliedLast.rawValue
    guard let provider = CGDataProvider(data: Data(px) as CFData),
          let small = CGImage(width: HGW, height: HGH, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: HGW * 4,
              space: space, bitmapInfo: CGBitmapInfo(rawValue: info), provider: provider,
              decode: nil, shouldInterpolate: true, intent: .defaultIntent),
          let ctx = CGContext(data: nil, width: 3900, height: 2280, bitsPerComponent: 8, bytesPerRow: 0,
              space: space, bitmapInfo: info) else { return nil }
    ctx.interpolationQuality = .high
    func pts(_ r: Ring) -> [CGPoint] { r.pts.map { CGPoint(x: ($0.0 - 72) * 60, y: ($0.1 - 16) * 60) } }
    ctx.saveGState()
    for r in chinaRings { ctx.addLines(between: pts(r)); ctx.closePath() }
    ctx.clip()
    ctx.draw(small, in: CGRect(x: 0, y: 0, width: 3900, height: 2280))
    // 田野和植被的细碎色斑，让大地不再是一整片色块
    var seed = 9
    func rnd() -> CGFloat { seed = seed * 16807 % 2147483647; return CGFloat(seed) / 2147483647 }
    let tones = [rgb(96, 140, 80), rgb(255, 244, 200), rgb(150, 116, 80)]
    for i in 0..<26000 {
        ctx.setFillColor(tones[i % 3].withAlphaComponent(0.04 + rnd() * 0.07).cgColor)
        let s = 4 + rnd() * 16
        ctx.fillEllipse(in: CGRect(x: rnd() * 3900, y: rnd() * 2280, width: s, height: s * 0.6))
    }
    ctx.restoreGState()
    ctx.setStrokeColor(rgb(140, 128, 110).withAlphaComponent(0.55).cgColor)
    ctx.setLineWidth(1.6)
    for r in chinaRings { ctx.addLines(between: pts(r)); ctx.strokePath() }
    return ctx.makeImage()
}

func terrainNode() -> SCNNode {
    var v: [SCNVector3] = [], nor: [SCNVector3] = [], uv: [CGPoint] = [], idx: [Int32] = []
    func h(_ i: Int, _ j: Int) -> Double {
        Double(heights[min(HGH - 1, max(0, j)) * HGW + min(HGW - 1, max(0, i))]) / 255 * 2.6
    }
    for j in 0..<HGH {
        for i in 0..<HGW {
            v.append(point(72 + Double(i) / Double(HGW - 1) * 65, 54 - Double(j) / Double(HGH - 1) * 38))
            let dx = h(i - 1, j) - h(i + 1, j), dz = h(i, j - 1) - h(i, j + 1)
            let len = sqrt(dx * dx + dz * dz + 0.09)
            nor.append(SCNVector3(dx / len, 0.3 / len, dz / len))
            uv.append(CGPoint(x: Double(i) / Double(HGW - 1), y: Double(j) / Double(HGH - 1)))
        }
    }
    for j in 0..<(HGH - 1) {
        for i in 0..<(HGW - 1) {
            let a = Int32(j * HGW + i), b = a + 1, c = a + Int32(HGW), d = c + 1
            idx += [a, c, b, b, c, d]
        }
    }
    let g = SCNGeometry(sources: [SCNGeometrySource(vertices: v), SCNGeometrySource(normals: nor),
        SCNGeometrySource(textureCoordinates: uv)], elements: [SCNGeometryElement(indices: idx, primitiveType: .triangles)])
    g.firstMaterial?.diffuse.contents = seasonTexture(0, 2)
    g.firstMaterial?.diffuse.mipFilter = .linear
    g.firstMaterial?.diffuse.maxAnisotropy = 16
    g.firstMaterial?.isDoubleSided = true
    g.firstMaterial?.lightingModel = .constant
    return SCNNode(geometry: g)
}

func ball(_ r: CGFloat, _ color: NSColor) -> SCNNode {
    let s = SCNSphere(radius: r)
    s.firstMaterial?.diffuse.contents = color
    return SCNNode(geometry: s)
}

func label(_ text: String) -> SCNNode {
    let t = SCNText(string: text, extrusionDepth: 0.5)
    t.font = NSFont.boldSystemFont(ofSize: 10)
    t.firstMaterial?.diffuse.contents = NSColor.black
    let n = SCNNode(geometry: t)
    n.scale = SCNVector3(0.035, 0.035, 0.035)
    n.constraints = [SCNBillboardConstraint()]
    return n
}

import SceneKit
import AppKit

let HGW = 390, HGH = 228
let heights: [UInt8] = {
    guard let u = Bundle.main.url(forResource: "height", withExtension: "bin"),
          let d = try? Data(contentsOf: u), d.count >= HGW * HGH else { return Array(repeating: 0, count: HGW * HGH) }
    return Array(d)
}()

func point(_ lng: Double, _ lat: Double, lift: Double = 0) -> SCNVector3 {
    var h = 0.0
    let fx = (lng - 72) / 65 * Double(HGW - 1), fy = (54 - lat) / 38 * Double(HGH - 1)
    if fx >= 0, fy >= 0, fx <= Double(HGW - 1), fy <= Double(HGH - 1) {
        h = Double(heights[Int(fy) * HGW + Int(fx)]) / 255 * 0.9
    }
    return SCNVector3((lng - 105) * 0.85, h + lift, 35 - lat)
}

func rgb(_ r: Int, _ g: Int, _ b: Int) -> NSColor {
    NSColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
}

// 地形贴图：高度分层设色 + 山体阴影 + 省界
func mapTexture(_ style: Int = 0) -> CGImage? {
    let inkRamp: [(Double, [Double])] = [(0, [238, 230, 208]), (0.25, [216, 208, 188]), (0.55, [160, 156, 142]), (1, [80, 82, 78])]
    let toonRamp: [(Double, [Double])] = [(0, [150, 218, 120]), (0.15, [184, 226, 118]), (0.4, [250, 214, 120]), (0.7, [222, 160, 104]), (1, [255, 255, 255])]
    let terrainRamp: [(Double, [Double])] = [(0, [168, 200, 140]), (0.1, [196, 212, 148]), (0.25, [226, 208, 148]),
        (0.45, [205, 170, 120]), (0.7, [170, 140, 118]), (1, [246, 244, 240])]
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
            let shade = min(1.18, max(0.72, 1 + Double(Int(heights[k]) - nw) / 70))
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
          let ctx = CGContext(data: nil, width: 2600, height: 1520, bitsPerComponent: 8, bytesPerRow: 0,
              space: space, bitmapInfo: info) else { return nil }
    ctx.interpolationQuality = .high
    func pts(_ r: Ring) -> [CGPoint] { r.pts.map { CGPoint(x: ($0.0 - 72) * 40, y: ($0.1 - 16) * 40) } }
    ctx.saveGState()
    for r in chinaRings { ctx.addLines(between: pts(r)); ctx.closePath() }
    ctx.clip()
    ctx.draw(small, in: CGRect(x: 0, y: 0, width: 2600, height: 1520))
    ctx.restoreGState()
    ctx.setStrokeColor(rgb(120, 80, 50).withAlphaComponent(0.7).cgColor)
    ctx.setLineWidth(2)
    for r in chinaRings { ctx.addLines(between: pts(r)); ctx.strokePath() }
    return ctx.makeImage()
}

func terrainNode() -> SCNNode {
    var v: [SCNVector3] = [], nor: [SCNVector3] = [], uv: [CGPoint] = [], idx: [Int32] = []
    func h(_ i: Int, _ j: Int) -> Double {
        Double(heights[min(HGH - 1, max(0, j)) * HGW + min(HGW - 1, max(0, i))]) / 255 * 0.9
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
    g.firstMaterial?.diffuse.contents = mapTexture()
    g.firstMaterial?.diffuse.mipFilter = .linear
    g.firstMaterial?.isDoubleSided = true
    g.firstMaterial?.lightingModel = .lambert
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

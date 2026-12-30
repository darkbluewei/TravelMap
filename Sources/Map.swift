import SceneKit
import CoreImage
import AppKit

// 高程网格 0.1°（真实地形数据），中国区域整体抬高形成立体底座
let HGW = 651, HGH = 381
let relief = 1.6
let heights: [UInt8] = {
    guard let u = Bundle.main.url(forResource: "height", withExtension: "bin"),
          let d = try? Data(contentsOf: u), d.count >= HGW * HGH else { return Array(repeating: 0, count: HGW * HGH) }
    return Array(d.prefix(HGW * HGH))
}()

func point(_ lng: Double, _ lat: Double, lift: Double = 0) -> SCNVector3 {
    var h = 0.0
    let fx = (lng - 72) / 65 * Double(HGW - 1), fy = (54 - lat) / 38 * Double(HGH - 1)
    if fx >= 0, fy >= 0, fx <= Double(HGW - 1), fy <= Double(HGH - 1) {
        // 双线性插值，让河流和航线贴着地表
        let i = min(HGW - 2, Int(fx)), j = min(HGH - 2, Int(fy))
        let u = fx - Double(i), v = fy - Double(j)
        let a = Double(heights[j * HGW + i]), b = Double(heights[j * HGW + i + 1])
        let c = Double(heights[(j + 1) * HGW + i]), d = Double(heights[(j + 1) * HGW + i + 1])
        // 与地形网格的两个三角面完全一致
        let t: Double = u + v <= 1 ? a + (b - a) * u + (c - a) * v
            : d + (c - d) * (1 - u) + (b - d) * (1 - v)
        h = t / 255 * relief
    }
    return SCNVector3((lng - 105) * 0.85, h + lift, 35 - lat)
}

func rgb(_ r: Int, _ g: Int, _ b: Int) -> NSColor {
    NSColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
}

// 预渲染的地表贴图：四季地形、水墨、卡通
private var textureCache: [String: CGImage] = [:]
func seasonTexture(_ style: Int, _ q: Int) -> CGImage? {
    let name = style == 0 ? "ground\(q)" : style == 1 ? "ink" : "toon"
    if let image = textureCache[name] { return image }
    guard let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
          let raw = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
    let input = CIImage(cgImage: raw)
    let soft = input.clampedToExtent().applyingGaussianBlur(sigma: 3.2).cropped(to: input.extent)
        .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0.92, kCIInputContrastKey: 0.8, kCIInputBrightnessKey: 0.045])
    let image = CIContext().createCGImage(soft, from: input.extent) ?? raw
    textureCache[name] = image
    return image
}

// 场景坐标 (x, z) 处的地面高度
func groundY(_ x: CGFloat, _ z: CGFloat) -> CGFloat {
    point(Double(x) / 0.85 + 105, 35 - Double(z)).y
}

// 脚下的接地阴影
func contactShadow() -> SCNNode {
    let img = NSImage(size: NSSize(width: 128, height: 128), flipped: false) { r in
        NSGradient(starting: NSColor.black.withAlphaComponent(0.45), ending: NSColor.black.withAlphaComponent(0))?
            .draw(in: NSBezierPath(ovalIn: r), relativeCenterPosition: .zero)
        return true
    }
    let g = SCNPlane(width: 1, height: 1)
    g.firstMaterial?.diffuse.contents = img
    g.firstMaterial?.lightingModel = .constant
    g.firstMaterial?.writesToDepthBuffer = false
    let n = SCNNode(geometry: g)
    n.eulerAngles.x = -.pi / 2
    n.position.y = 0.015
    n.renderingOrder = 12
    n.castsShadow = false
    return n
}

func terrainNode() -> SCNNode {
    var v: [SCNVector3] = [], nor: [SCNVector3] = [], uv: [CGPoint] = [], idx: [Int32] = []
    func h(_ i: Int, _ j: Int) -> Double {
        Double(heights[min(HGH - 1, max(0, j)) * HGW + min(HGW - 1, max(0, i))]) / 255 * relief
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
    g.firstMaterial?.shaderModifiers = [.fragment: terrainDetailShader]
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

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

func terrainNode() -> SCNNode {
    var v: [SCNVector3] = [], rgb: [Float] = [], idx: [Int32] = []
    for j in 0..<HGH {
        for i in 0..<HGW {
            let lng = 72 + Double(i) / Double(HGW - 1) * 65
            let lat = 54 - Double(j) / Double(HGH - 1) * 38
            let h = Float(heights[j * HGW + i]) / 255
            v.append(point(lng, lat))
            let c: [Float] = h < 0.004 ? [0.55, 0.77, 0.80] : h < 0.12 ? [0.36, 0.56, 0.30]
                : h < 0.35 ? [0.80, 0.68, 0.36] : h < 0.65 ? [0.62, 0.55, 0.45] : [0.93, 0.93, 0.95]
            rgb += c
        }
    }
    for j in 0..<(HGH - 1) {
        for i in 0..<(HGW - 1) {
            let a = Int32(j * HGW + i), b = a + 1, c = a + Int32(HGW), d = c + 1
            idx += [a, c, b, b, c, d]
        }
    }
    let colors = SCNGeometrySource(data: rgb.withUnsafeBufferPointer { Data(buffer: $0) }, semantic: .color,
        vectorCount: v.count, usesFloatComponents: true, componentsPerVector: 3,
        bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
    let g = SCNGeometry(sources: [SCNGeometrySource(vertices: v), colors],
                        elements: [SCNGeometryElement(indices: idx, primitiveType: .triangles)])
    g.firstMaterial?.isDoubleSided = true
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

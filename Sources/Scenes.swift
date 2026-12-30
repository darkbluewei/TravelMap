import SceneKit
import AppKit
import SwiftUI

// 地表实时细节：按底图颜色判断地貌，逐像素绘制，放大不糊
let terrainDetailShader = """
float tm_hash(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }
float tm_noise(float2 p) {
    float2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
    return mix(mix(tm_hash(i), tm_hash(i + float2(1, 0)), f.x), mix(tm_hash(i + float2(0, 1)), tm_hash(i + float2(1, 1)), f.x), f.y);
}
// 每个格子一个树冠：返回明暗，空隙为负
float tm_canopy(float2 p) {
    float2 i = floor(p), f = fract(p); float best = 9.0; float2 d = float2(0);
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        float2 g = float2(x, y);
        float2 r = g + float2(tm_hash(i + g), tm_hash(i + g + 17.0)) - f;
        float l = dot(r, r); if (l < best) { best = l; d = r; }
    }
    return best > 0.32 ? -0.35 : clamp((d.x + d.y) * 0.9, -0.5, 0.6);
}
#pragma body
float2 p = _surface.diffuseTexcoord * float2(55.25, 38.0);
float px = max(length(fwidth(p)), 0.00001);
float3 c = _output.color.rgb;
float3 s = pow(max(c, float3(0)), float3(0.4545));
float near = 1.0 - smoothstep(0.025, 0.07, px);
float mid = 1.0 - smoothstep(0.06, 0.2, px);
float k = 1.0 + (tm_noise(p * 40.0) - 0.5) * 0.16 * near + (tm_noise(p * 9.0) - 0.5) * 0.12 * mid;
if (s.b > s.r + 0.05 && s.b > s.g - 0.03) {
    float w = sin(p.y * 22.0 + tm_noise(p * 3.0) * 7.0 + scn_frame.time * 1.6);
    k += smoothstep(0.86, 1.0, w) * 0.35 * mid;
} else if (s.g > s.r + 0.015 && s.g > s.b) {
    k += tm_canopy(p * 13.0) * 0.45 * near;
} else if (s.r > 0.66 && s.r > s.g && s.g > s.b + 0.07) {
    float w = fract(p.x * 4.0 + p.y * 2.0 + tm_noise(p * 2.0) * 2.5);
    k += (smoothstep(0.0, 0.75, w) - smoothstep(0.75, 0.82, w) - 0.5) * 0.3 * mid;
} else if (dot(s, float3(0.333)) > 0.68) {
    k += (abs(tm_noise(p * float2(14.0, 5.0)) - 0.5) - 0.2) * 0.55 * mid;
} else {
    float2 q = p * 6.0 + tm_noise(p * 2.0);
    float edge = min(min(fract(q.x), fract(q.y)), 0.2) * 5.0;
    k += ((tm_hash(floor(q)) - 0.5) * 0.22 - (1.0 - edge) * 0.12) * mid;
}
float3 o = c * mix(1.0, k, 0.4);
o = mix(o, float3(dot(o, float3(0.333))), 0.08);
float2 uv = _surface.diffuseTexcoord;
float3 tint = mix(float3(0.93, 0.99, 1.04), float3(1.05, 0.99, 0.94), clamp(uv.x * 0.4 + uv.y * 0.6, 0.0, 1.0));
float3 zone = float3(1.0);
if (s.b > s.r + 0.05 && s.b > s.g - 0.03) zone = float3(0.66, 0.9, 1.08);
else if (s.g > s.r + 0.015 && s.g > s.b) zone = float3(0.82, 1.08, 0.76);
else if (s.r > s.g && s.g > s.b + 0.07) zone = float3(1.1, 0.98, 0.76);
else if (dot(s, float3(0.333)) > 0.68) zone = float3(1.06, 1.08, 1.14);
else zone = float3(1.04, 0.9, 0.86);
float3 v = o * tint * zone * 0.9 + float3(0.035);
_output.color.rgb = max(mix(float3(dot(v, float3(0.333))), v, 1.18), float3(0.0));
"""

private func picture(_ w: CGFloat, _ h: CGFloat, _ draw: @escaping () -> Void) -> NSImage {
    NSImage(size: NSSize(width: w, height: h), flipped: false) { _ in draw(); return true }
}

private func flat(_ image: NSImage, _ w: CGFloat, _ h: CGFloat) -> SCNNode {
    let g = SCNPlane(width: w, height: h)
    g.firstMaterial?.diffuse.contents = image
    g.firstMaterial?.lightingModel = .constant
    g.firstMaterial?.writesToDepthBuffer = false
    let n = SCNNode(geometry: g)
    n.castsShadow = false
    n.renderingOrder = 30
    return n
}

// 热门景点：地面热力光圈 + 系统表情立牌
func hotspotNode() -> SCNNode {
    let spots: [(String, String, Double, Double, Int)] = [
        ("🏯", "故宫", 116.39, 39.92, 3), ("🗿", "兵马俑", 109.27, 34.38, 3), ("🐼", "成都熊猫", 104.15, 30.73, 3),
        ("🛶", "西湖", 120.14, 30.25, 3), ("⛰️", "张家界", 110.48, 29.12, 3), ("🛕", "布达拉宫", 91.12, 29.66, 3),
        ("🚣", "桂林山水", 110.29, 25.27, 3), ("🎡", "外滩", 121.49, 31.24, 3), ("🐪", "敦煌鸣沙山", 94.67, 40.09, 2),
        ("🏞️", "九寨沟", 103.92, 33.26, 2), ("❄️", "哈尔滨冰雪", 126.57, 45.78, 2), ("🏖️", "三亚", 109.51, 18.25, 2),
        ("🏘️", "丽江古城", 100.23, 26.87, 2), ("🌊", "青海湖", 100.2, 36.9, 2), ("🦌", "喀纳斯", 87.02, 48.7, 2),
        ("🌉", "香港", 114.17, 22.3, 2), ("🌃", "重庆洪崖洞", 106.58, 29.56, 2), ("🌿", "呼伦贝尔", 119.7, 49.2, 2)]
    let root = SCNNode()
    for (icon, name, lng, lat, heat) in spots {
        let holder = SCNNode()
        holder.position = point(lng, lat)
        holder.name = String(heat)
        let glow = flat(picture(128, 128) {
            NSGradient(starting: NSColor.systemOrange.withAlphaComponent(0.7), ending: NSColor.systemRed.withAlphaComponent(0))?
                .draw(in: NSBezierPath(ovalIn: NSRect(x: 0, y: 0, width: 128, height: 128)), relativeCenterPosition: .zero)
        }, CGFloat(heat) * 0.45, CGFloat(heat) * 0.45)
        glow.eulerAngles.x = -.pi / 2
        glow.position.y = 0.03
        glow.renderingOrder = 13
        glow.runAction(.repeatForever(.sequence([.fadeOpacity(to: 0.45, duration: 1.1), .fadeOpacity(to: 1, duration: 1.1)])))
        let card = flat(picture(256, 200) {
            let big: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 112)]
            let small: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: 34), .foregroundColor: NSColor(white: 0.12, alpha: 1)]
            let a = icon as NSString, b = name as NSString
            let w = b.size(withAttributes: small).width
            a.draw(at: NSPoint(x: 128 - a.size(withAttributes: big).width / 2, y: 58), withAttributes: big)
            NSColor.white.withAlphaComponent(0.92).setFill()
            NSBezierPath(roundedRect: NSRect(x: 112 - w / 2, y: 4, width: w + 32, height: 50), xRadius: 25, yRadius: 25).fill()
            b.draw(at: NSPoint(x: 128 - w / 2, y: 8), withAttributes: small)
        }, 1.28, 1)
        card.position.y = 0.5
        let stand = SCNNode()
        stand.constraints = [SCNBillboardConstraint()]
        stand.addChildNode(card)
        holder.addChildNode(glow)
        holder.addChildNode(stand)
        root.addChildNode(holder)
    }
    return root
}

// 长城：沿真实走向，贴着地形起伏，带烽火台
func greatWallNode() -> SCNNode {
    let line: [(Double, Double)] = [(98.3, 39.8), (100.45, 38.93), (102.6, 37.93), (104.2, 37.5), (106.3, 38.3), (108.0, 37.9),
        (109.75, 38.3), (111.3, 39.4), (113.3, 40.1), (114.9, 40.8), (116.0, 40.36), (117.2, 40.65), (118.9, 40.2), (119.77, 39.98)]
    let root = SCNNode()
    let stone = mat(rgb(226, 210, 180), shine: 0.05)
    var count = 0
    for i in 1..<line.count {
        let a = line[i - 1], b = line[i]
        let steps = max(2, Int(hypot(b.0 - a.0, b.1 - a.1) / 0.08))
        for q in 0..<steps {
            let t = Double(q) / Double(steps), u = Double(q + 1) / Double(steps)
            let p = point(a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t)
            let n = point(a.0 + (b.0 - a.0) * u, a.1 + (b.1 - a.1) * u)
            let dx = n.x - p.x, dy = n.y - p.y, dz = n.z - p.z
            let wall = SCNBox(width: 0.028, height: 0.05, length: sqrt(dx * dx + dy * dy + dz * dz) + 0.01, chamferRadius: 0)
            wall.materials = [stone]
            let w = SCNNode(geometry: wall)
            w.position = SCNVector3((p.x + n.x) / 2, (p.y + n.y) / 2 + 0.035, (p.z + n.z) / 2)
            w.look(at: SCNVector3(n.x, n.y + 0.035, n.z))
            root.addChildNode(w)
            if count % 7 == 0 {
                let tower = SCNBox(width: 0.062, height: 0.11, length: 0.062, chamferRadius: 0.008)
                tower.materials = [stone]
                let k = SCNNode(geometry: tower)
                k.position = SCNVector3(p.x, p.y + 0.05, p.z)
                root.addChildNode(k)
            }
            count += 1
        }
    }
    return root.flattenedClone()
}

// 到访热力图：按城市到达次数着色，光斑贴着地形铺开
func heatPatch(_ lng: Double, _ lat: Double, _ count: Int) -> SCNNode {
    let colors: [NSColor] = [.systemGreen, .systemYellow, .systemOrange, .systemRed]
    let color = colors[min(count, 4) - 1]
    let radius = 0.55 * sqrt(Double(min(count, 9)))  // 场景单位
    let n = 24
    var v: [SCNVector3] = [], uv: [CGPoint] = [], idx: [Int32] = []
    for j in 0...n {
        for i in 0...n {
            let u = Double(i) / Double(n), w = Double(j) / Double(n)
            v.append(point(lng + (u - 0.5) * 2 * radius / 0.85, lat - (w - 0.5) * 2 * radius, lift: 0.04))
            uv.append(CGPoint(x: u, y: w))
        }
    }
    for j in 0..<n {
        for i in 0..<n {
            let a = Int32(j * (n + 1) + i), b = a + 1, c = a + Int32(n + 1), d = c + 1
            idx += [a, c, b, b, c, d]
        }
    }
    let g = SCNGeometry(sources: [SCNGeometrySource(vertices: v), SCNGeometrySource(textureCoordinates: uv)],
                        elements: [SCNGeometryElement(indices: idx, primitiveType: .triangles)])
    let image = NSImage(size: NSSize(width: 256, height: 256), flipped: false) { r in
        NSGradient(colorsAndLocations: (color.withAlphaComponent(0.6), 0), (color.withAlphaComponent(0.3), 0.45),
                   (color.withAlphaComponent(0), 1))?
            .draw(in: NSBezierPath(ovalIn: r), relativeCenterPosition: .zero)
        return true
    }
    let m = SCNMaterial()
    m.diffuse.contents = image
    m.lightingModel = .constant
    m.writesToDepthBuffer = false
    m.isDoubleSided = true
    g.materials = [m]
    let node = SCNNode(geometry: g)
    node.castsShadow = false
    node.renderingOrder = 14
    return node
}

// 人物醒目标记：脚下发光圈 + 头顶指针，永远不被地形挡住
func heroBeacon() -> SCNNode {
    let yellow = NSColor(red: 1.0, green: 0.86, blue: 0.1, alpha: 1)
    let ring = flat(picture(256, 256) {
        let p = NSBezierPath(ovalIn: NSRect(x: 20, y: 20, width: 216, height: 216))
        NSColor(white: 0.08, alpha: 0.8).setStroke(); p.lineWidth = 34; p.stroke()
        yellow.setStroke(); p.lineWidth = 20; p.stroke()
    }, 1.0, 1.0)
    ring.name = "ring"
    ring.eulerAngles.x = -.pi / 2
    ring.position.y = 0.05
    ring.renderingOrder = 40
    ring.geometry?.firstMaterial?.readsFromDepthBuffer = false
    ring.opacity = 0.9
    ring.runAction(.repeatForever(.sequence([.scale(to: 1.25, duration: 0.7), .scale(to: 1, duration: 0.7)])))
    let pin = flat(picture(128, 128) {
        let p = NSBezierPath()
        p.move(to: NSPoint(x: 64, y: 12)); p.line(to: NSPoint(x: 18, y: 108)); p.line(to: NSPoint(x: 110, y: 108)); p.close()
        p.lineJoinStyle = .round
        NSColor.white.setStroke(); p.lineWidth = 16; p.stroke()
        NSColor.systemRed.setFill(); p.fill()
    }, 0.34, 0.34)
    pin.geometry?.firstMaterial?.readsFromDepthBuffer = false
    pin.renderingOrder = 41
    let top = SCNNode()
    top.position.y = 1.35
    top.constraints = [SCNBillboardConstraint()]
    top.addChildNode(pin)
    pin.runAction(.repeatForever(.sequence([.moveBy(x: 0, y: 0.12, z: 0, duration: 0.5), .moveBy(x: 0, y: -0.12, z: 0, duration: 0.5)])))
    let root = SCNNode()
    root.addChildNode(ring)
    root.addChildNode(top)
    return root
}

// 城市联想：汉字、全拼、首字母都能搜
let cityIndex: [(name: String, full: String, short: String)] = DB.cities.keys.map { name in
    let latin = (name.applyingTransform(.toLatin, reverse: false)?
        .applyingTransform(.stripDiacritics, reverse: false) ?? "").lowercased()
    let parts = latin.split(separator: " ")
    return (name, parts.joined(), String(parts.compactMap { $0.first }))
}.sorted { $0.full < $1.full }

func citySuggest(_ text: String) -> [String] {
    let q = text.lowercased().trimmingCharacters(in: .whitespaces)
    if q.isEmpty || DB.cities[q] != nil { return [] }
    let first = cityIndex.filter { $0.name.hasPrefix(q) || $0.full.hasPrefix(q) || $0.short.hasPrefix(q) }
    let rest = cityIndex.filter { c in c.name.contains(q) && !first.contains { $0.name == c.name } }
    return Array((first + rest).prefix(6).map { $0.name })
}

struct CityMenu: View {
    @Binding var city: String
    var body: some View {
        Menu {
            Menu("热门城市") {
                ForEach("北京 天津 上海 广州 深圳 成都 重庆 西安 杭州 南京 武汉 长沙 昆明 南宁 哈尔滨 拉萨".split(separator: " ").map(String.init), id: \.self) { n in
                    Button(n) { city = n }
                }
            }
            ForEach(Array(Set(cityIndex.compactMap { $0.full.first })).sorted(), id: \.self) { letter in
                Menu(String(letter).uppercased()) {
                    ForEach(cityIndex.filter { $0.full.first == letter }.map { $0.name }, id: \.self) { n in
                        Button(n) { city = n }
                    }
                }
            }
        } label: { Image(systemName: "chevron.down.circle") }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("从列表选择城市")
    }
}

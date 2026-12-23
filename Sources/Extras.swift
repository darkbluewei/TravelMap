import SwiftUI
import SceneKit
import AppKit

struct Look {
    var hair = Color(red: 0.35, green: 0.24, blue: 0.17)
    var shirt = Color(red: 0.11, green: 0.25, blue: 0.58)
    var chest = ""
    var style = 0   // 0 戴帽子 1 短发 2 长发
    var pet = 0     // 0 无 1 小狗 2 小猫
}

private let ink = rgb(74, 53, 36)

private func write(_ text: String, _ rect: CGRect, _ size: CGFloat, bold: Bool = false, color: NSColor = ink) {
    let font = bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size)
    (text as NSString).draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                            attributes: [.font: font, .foregroundColor: color])
}

// 按比例裁切铺满
private func fill(_ image: NSImage, _ r: CGRect) {
    let s = max(r.width / image.size.width, r.height / image.size.height)
    let w = image.size.width * s, h = image.size.height * s
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: r, xRadius: 14, yRadius: 14).addClip()
    image.draw(in: CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h), from: .zero,
               operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    NSGraphicsContext.restoreGraphicsState()
}

private func page(_ w: CGFloat, _ h: CGFloat, _ body: @escaping () -> Void) -> NSImage {
    NSImage(size: NSSize(width: w, height: h), flipped: true) { r in
        rgb(249, 242, 225).setFill(); r.fill()
        rgb(181, 101, 74).setStroke()
        let frame = NSBezierPath(roundedRect: r.insetBy(dx: 14, dy: 14), xRadius: 20, yRadius: 20)
        frame.lineWidth = 3; frame.stroke()
        body()
        return true
    }
}

enum PostKind: String { case card = "旅行明信片", stop = "本站明信片", journal = "旅行手账", cover = "旅行封面" }

func makePage(_ kind: PostKind, title: String, stops: [Stop], km: Double, current: Int,
              map: NSImage, photo: NSImage?) -> NSImage {
    let first = stops[0].date, last = stops[stops.count - 1].date
    let days = Int((last.timeIntervalSince(first) / 86400).rounded()) + 1
    let sub = "\(dayFormat.string(from: first)) – \(dayFormat.string(from: last)) · 共\(days)天"
    let name = title.isEmpty ? stops.map { $0.city }.joined(separator: " → ") : title
    switch kind {
    case .card:
        return page(1200, 800) {
            fill(map, CGRect(x: 40, y: 40, width: 700, height: 720))
            write(name, CGRect(x: 770, y: 50, width: 390, height: 110), 38, bold: true)
            write(sub + "\n约 \(Int(km.rounded())) 公里", CGRect(x: 770, y: 170, width: 390, height: 70), 20)
            write(stops.map { "• " + $0.city }.joined(separator: "\n"),
                  CGRect(x: 770, y: 260, width: 390, height: 230), 22)
            if let p = photo { fill(p, CGRect(x: 770, y: 510, width: 390, height: 250)) }
        }
    case .stop:
        let s = stops[current], c = DB.cards[s.city]
        let food = "美食：" + (c?.food ?? "—"), spots = "景点：" + (c?.spots ?? "—")
        let lines: [String] = [dayFormat.string(from: s.date), c?.title ?? "", food, spots, s.note]
        return page(1200, 800) {
            fill(map, CGRect(x: 40, y: 40, width: 700, height: 720))
            write(s.city, CGRect(x: 770, y: 60, width: 390, height: 90), 64, bold: true)
            write(lines.joined(separator: "\n\n"),
                  CGRect(x: 770, y: 170, width: 390, height: 330), 22)
            if let p = photo { fill(p, CGRect(x: 770, y: 510, width: 390, height: 250)) }
        }
    case .cover:
        return page(1080, 1440) {
            write(name, CGRect(x: 60, y: 70, width: 960, height: 190), 70, bold: true)
            write(sub, CGRect(x: 60, y: 270, width: 960, height: 50), 30)
            fill(map, CGRect(x: 40, y: 350, width: 1000, height: 1050))
        }
    case .journal:
        let top: CGFloat = photo == nil ? 640 : 1020
        return page(1000, top + CGFloat(stops.count) * 210 + 40) {
            write(name, CGRect(x: 50, y: 40, width: 900, height: 60), 40, bold: true)
            write(sub + " · 约 \(Int(km.rounded())) 公里", CGRect(x: 50, y: 110, width: 900, height: 34), 20)
            fill(map, CGRect(x: 50, y: 160, width: 900, height: 450))
            if let p = photo { fill(p, CGRect(x: 50, y: 630, width: 900, height: 360)) }
            for (i, s) in stops.enumerated() {
                let y = top + CGFloat(i) * 210, c = DB.cards[s.city]
                let how = i == 0 ? "出发" : (modeIcon[s.mode] ?? "") + " 抵达"
                write("\(dayFormat.string(from: s.date))  \(how)  \(s.city)", CGRect(x: 50, y: y, width: 900, height: 40), 28, bold: true)
                let lines = [c.map { "\($0.title)\n美食：\($0.food)\n景点：\($0.spots)" } ?? "", s.note.isEmpty ? "" : "备注：\(s.note)"]
                write(lines.joined(separator: "\n"), CGRect(x: 50, y: y + 48, width: 900, height: 140), 20)
            }
        }
    }
}

func savePNG(_ image: NSImage, _ name: String) -> Bool {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = name + ".png"
    guard panel.runModal() == .OK, let url = panel.url,
          let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
          let data = rep.representation(using: .png, properties: [:]) else { return false }
    return (try? data.write(to: url)) != nil
}

struct LookView: View {
    @ObservedObject var s: Store
    var body: some View {
        VStack(alignment: .leading) {
            Picker("地图风格", selection: $s.mapStyle) {
                Text("地形").tag(0); Text("水墨").tag(1); Text("卡通").tag(2)
            }
            Picker("季节", selection: $s.season) {
                Text("自动").tag(0); Text("春").tag(4); Text("夏").tag(7); Text("秋").tag(10); Text("冬").tag(1)
            }
            HStack { ColorPicker("发色", selection: $s.look.hair); ColorPicker("衣服", selection: $s.look.shirt) }
            TextField("胸前文字", text: $s.look.chest)
            Picker("发型", selection: $s.look.style) { Text("戴帽子").tag(0); Text("短发").tag(1); Text("长发").tag(2) }
            Picker("宠物", selection: $s.look.pet) { Text("无宠物").tag(0); Text("小狗").tag(1); Text("小猫").tag(2) }
            HStack {
                Button("🖼 添加照片") { s.addPhoto() }
                Button("📮 生成明信片") { s.export(.card) }
                Button("📮 本站明信片") { s.export(.stop) }
            }
            HStack {
                Button("📜 生成旅行手账") { s.export(.journal) }
                Button("🖼 导出封面") { s.export(.cover) }
            }
        }
    }
}

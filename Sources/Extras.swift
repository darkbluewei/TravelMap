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

private let ink = rgb(29, 29, 31), muted = rgb(120, 112, 104), coral = rgb(255, 107, 74)

private func font(_ size: CGFloat, serif: Bool) -> NSFont {
    if serif, let f = NSFont(name: "STSongti-SC-Black", size: size) { return f }
    return NSFont.systemFont(ofSize: size, weight: serif ? .heavy : .regular)
}
private func write(_ text: String, _ rect: CGRect, _ size: CGFloat, serif: Bool = false, color: NSColor = ink) {
    let p = NSMutableParagraphStyle(); p.lineSpacing = size * 0.3
    (text as NSString).draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                            attributes: [.font: font(size, serif: serif), .foregroundColor: color, .paragraphStyle: p])
}
private func fill(_ image: NSImage, _ r: CGRect, _ radius: CGFloat = 18) {
    let s = max(r.width / image.size.width, r.height / image.size.height)
    let w = image.size.width * s, h = image.size.height * s
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).addClip()
    image.draw(in: CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h), from: .zero,
               operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    NSGraphicsContext.restoreGraphicsState()
}
private func page(_ w: CGFloat, _ h: CGFloat, _ body: @escaping () -> Void) -> NSImage {
    NSImage(size: NSSize(width: w, height: h), flipped: true) { r in
        rgb(252, 249, 243).setFill(); r.fill()
        body()
        return true
    }
}
private func dot(_ x: CGFloat, _ y: CGFloat) {
    coral.setFill(); NSBezierPath(ovalIn: CGRect(x: x, y: y, width: 12, height: 12)).fill()
}
private func stat(_ value: Int, _ unit: String, _ x: CGFloat, _ y: CGFloat) {
    write("\(value)", CGRect(x: x, y: y, width: 130, height: 46), 34, serif: true, color: coral)
    write(unit, CGRect(x: x, y: y + 46, width: 130, height: 24), 14, color: muted)
}

enum PostKind: String { case card = "旅行明信片", stop = "本站明信片", journal = "旅行手账", cover = "旅行封面" }

func makePage(_ kind: PostKind, title: String, stops: [Stop], km: Double, current: Int,
              map: NSImage, photo: NSImage?) -> NSImage {
    let first = stops[0].date, last = stops[stops.count - 1].date
    let days = Int((last.timeIntervalSince(first) / 86400).rounded()) + 1
    let sub = "\(dayFormat.string(from: first))  —  \(dayFormat.string(from: last))"
    let name = title.isEmpty ? "\(stops[0].city)到\(stops[stops.count - 1].city)" : title
    let total = Int(km.rounded())
    switch kind {
    case .card:
        return page(1200, 800) {
            fill(map, CGRect(x: 28, y: 28, width: 704, height: 744))
            write("TRAVEL POSTCARD", CGRect(x: 772, y: 48, width: 390, height: 24), 14, color: coral)
            write(name, CGRect(x: 772, y: 80, width: 390, height: 120), 42, serif: true)
            write(sub, CGRect(x: 772, y: 208, width: 390, height: 28), 16, color: muted)
            stat(days, "天", 772, 256); stat(stops.count, "座城市", 902, 256); stat(total, "公里", 1032, 256)
            let shown = Array(stops.prefix(photo == nil ? 11 : 5))
            for (i, s) in shown.enumerated() {
                let y = 362 + CGFloat(i) * 34
                dot(774, y + 7)
                write(s.city, CGRect(x: 798, y: y, width: 250, height: 30), 19)
                write(String(dayFormat.string(from: s.date).dropFirst(5)), CGRect(x: 1080, y: y + 3, width: 90, height: 26), 14, color: muted)
            }
            if let p = photo { fill(p, CGRect(x: 772, y: 550, width: 400, height: 222)) }
        }
    case .stop:
        let s = stops[current], c = DB.cards[s.city]
        let food = c?.food ?? "—", spots = c?.spots ?? "—"
        return page(1200, 800) {
            fill(map, CGRect(x: 28, y: 28, width: 704, height: 744))
            write(dayFormat.string(from: s.date), CGRect(x: 772, y: 52, width: 390, height: 28), 16, color: coral)
            write(s.city, CGRect(x: 772, y: 86, width: 390, height: 100), 72, serif: true)
            write(c?.title ?? "", CGRect(x: 772, y: 192, width: 390, height: 56), 18, color: muted)
            write("味道", CGRect(x: 772, y: 264, width: 390, height: 24), 14, color: coral)
            write(food, CGRect(x: 772, y: 292, width: 390, height: 70), 19)
            write("风景", CGRect(x: 772, y: 372, width: 390, height: 24), 14, color: coral)
            write(spots, CGRect(x: 772, y: 400, width: 390, height: 70), 19)
            write(s.note, CGRect(x: 772, y: 484, width: 390, height: 56), 16, color: muted)
            if let p = photo { fill(p, CGRect(x: 772, y: 550, width: 400, height: 222)) }
        }
    case .cover:
        return page(1080, 1440) {
            fill(map, CGRect(x: 0, y: 0, width: 1080, height: 1440), 0)
            let gradient = NSGradient(starting: .clear, ending: NSColor.black.withAlphaComponent(0.75))
            gradient?.draw(in: CGRect(x: 0, y: 860, width: 1080, height: 580), angle: 90)
            write(name, CGRect(x: 70, y: 1090, width: 940, height: 190), 82, serif: true, color: .white)
            write("\(sub)\n\(days)天 · \(stops.count)座城市 · \(total)公里", CGRect(x: 70, y: 1300, width: 940, height: 100), 28, color: .white)
        }
    case .journal:
        let top: CGFloat = photo == nil ? 760 : 1150
        return page(1000, top + CGFloat(stops.count) * 210 + 40) {
            write(name, CGRect(x: 60, y: 52, width: 880, height: 70), 46, serif: true)
            write("\(sub)  ·  \(total) 公里", CGRect(x: 60, y: 130, width: 880, height: 30), 17, color: muted)
            fill(map, CGRect(x: 40, y: 190, width: 920, height: 540))
            if let p = photo { fill(p, CGRect(x: 40, y: 750, width: 920, height: 370)) }
            coral.withAlphaComponent(0.3).setFill()
            CGRect(x: 65, y: top + 14, width: 2, height: CGFloat(stops.count - 1) * 210).fill()
            for (i, s) in stops.enumerated() {
                let y = top + CGFloat(i) * 210, c = DB.cards[s.city]
                dot(60, y + 12)
                write(s.city, CGRect(x: 96, y: y, width: 500, height: 44), 30, serif: true)
                let how = i == 0 ? "出发" : (modeIcon[s.mode] ?? "") + " 抵达"
                write("\(dayFormat.string(from: s.date))  \(how)", CGRect(x: 640, y: y + 10, width: 300, height: 26), 15, color: muted)
                var lines: [String] = []
                if let c = c { lines = [c.title, "味道：" + c.food, "风景：" + c.spots] }
                if !s.note.isEmpty { lines.append("备注：" + s.note) }
                write(lines.joined(separator: "\n"), CGRect(x: 96, y: y + 52, width: 840, height: 145), 17)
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


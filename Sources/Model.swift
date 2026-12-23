import Foundation
import SceneKit

struct Card { let title, food, spots: String }

enum DB {
    static func text(_ n: String) -> [String] {
        guard let u = Bundle.main.url(forResource: n, withExtension: "txt"),
              let s = try? String(contentsOf: u, encoding: .utf8) else { return [] }
        return s.split(separator: "\n").map(String.init)
    }
    static let cities: [String: (lng: Double, lat: Double)] = {
        var d: [String: (lng: Double, lat: Double)] = [:]
        for l in text("cities") {
            let a = l.split(separator: ":")
            guard a.count == 2 else { continue }
            let p = a[1].split(separator: ",").compactMap { Double($0) }
            if p.count == 2 { d[String(a[0])] = (p[0], p[1]) }
        }
        return d
    }()
    static let types: [String: String] = {
        var d: [String: String] = [:]
        for l in text("types") {
            let a = l.components(separatedBy: ":")
            if a.count == 2 { d[a[0]] = a[1] }
        }
        return d
    }()
    static let cards: [String: Card] = {
        var d: [String: Card] = [:]
        for l in text("cards") {
            let a = l.components(separatedBy: "|")
            if a.count == 4 { d[a[0]] = Card(title: a[1], food: a[2], spots: a[3]) }
        }
        return d
    }()
    static func km(_ a: String, _ b: String) -> Double {
        guard let p = cities[a], let q = cities[b] else { return 0 }
        let r = Double.pi / 180
        let h = pow(sin((q.lat - p.lat) * r / 2), 2)
            + cos(p.lat * r) * cos(q.lat * r) * pow(sin((q.lng - p.lng) * r / 2), 2)
        return 12742 * asin(sqrt(h))
    }
}

struct Row: Identifiable, Codable {
    var id = UUID()
    var c = "", d = "", m = "train", n = "", s = "1"
    enum CodingKeys: String, CodingKey { case c, d, m, n, s }
}
struct Trip: Codable { var t: String; var r: [Row] }

struct Stop { let city: String; let date: Date; let mode: String; let via: [String]; let note: String; let stay: Double }

let dayFormat: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd"
    return f
}()

// 校验规则与网页版一致
func parseStops(_ rows: [Row]) -> (stops: [Stop], error: String?) {
    var stops: [Stop] = []
    var pending: [String] = []
    for row in rows {
        var c = row.c.trimmingCharacters(in: .whitespaces)
        if c.hasSuffix("市") && DB.cities[c] == nil { c.removeLast() }
        if c.isEmpty && row.d.isEmpty { continue }
        if DB.cities[c] == nil { return ([], "暂不支持“\(c)”，请从提示列表里选择城市") }
        if row.d.isEmpty {
            if stops.isEmpty { return ([], "第一个地点需要填写日期") }
            pending.append(c)
            continue
        }
        guard let date = dayFormat.date(from: row.d) else { return ([], "日期格式应为 2026-10-01") }
        if stops.last?.city == c { return ([], "相邻两个地点不能相同") }
        if let last = stops.last, date < last.date { return ([], "日期需要按先后顺序填写（后一站不能早于前一站）") }
        stops.append(Stop(city: c, date: date, mode: stops.isEmpty ? "" : row.m, via: pending,
                          note: row.n, stay: Double(row.s) ?? 1))
        pending = []
    }
    if !pending.isEmpty { return ([], "最后一个地点需要填写日期") }
    if stops.count < 2 { return ([], "至少需要两个地点") }
    return (stops, nil)
}

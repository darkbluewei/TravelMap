import Foundation

let europe = Set("莫斯科,圣彼得堡,明斯克,喀山,下诺夫哥罗德,萨马拉,伏尔加格勒,罗斯托夫,索契,加里宁格勒,雅罗斯拉夫尔,阿尔汉格尔斯克,阿斯特拉罕,沃罗涅日".components(separatedBy: ","))
let islands = ["东京": "jp", "大阪": "jp", "京都": "jp", "札幌": "jp", "福冈": "jp", "马尼拉": "ph", "雅加达": "jv"]
let abroad = europe.union(islands.keys).union("比什凯克,奥什,首尔,釜山,平壤,乌兰巴托,河内,胡志明市,岘港,曼谷,清迈,金边,暹粒,万象,琅勃拉邦,仰光,新加坡,吉隆坡".components(separatedBy: ","))
func region(_ c: String) -> String { europe.contains(c) ? "eu" : (islands[c] ?? "as") }

// 城市邻接图：自驾连最近 5 城，火车连最近 3 城（同网页版）
enum Router {
    static var cache: [String: [String: [(String, Double)]]] = [:]
    static func graph(_ mode: String) -> [String: [(String, Double)]] {
        if let g = cache[mode] { return g }
        let all = Array(DB.cities.keys)
        var g: [String: [(String, Double)]] = [:]
        for a in all {
            let near = all.filter { $0 != a && region($0) == region(a) }
                .map { ($0, DB.km(a, $0)) }.sorted { $0.1 < $1.1 }
            for (b, d) in near.prefix(mode == "car" ? 5 : 3) {
                g[a, default: []].append((b, d))
                g[b, default: []].append((a, d))
            }
        }
        cache[mode] = g
        return g
    }
    static func route(_ a: String, _ b: String, _ mode: String) -> [String] {
        let g = graph(mode)
        var dist: [String: Double] = [a: 0], prev: [String: String] = [:]
        var done = Set<String>()
        while let u = dist.filter({ !done.contains($0.key) }).min(by: { $0.value < $1.value }) {
            if u.key == b { break }
            done.insert(u.key)
            for (v, d) in g[u.key] ?? [] where u.value + d < dist[v] ?? 1e9 {
                dist[v] = u.value + d
                prev[v] = u.key
            }
        }
        var path = [b]
        while path[0] != a, let p = prev[path[0]] { path.insert(p, at: 0) }
        return path[0] == a ? path : [a, b]
    }
}

func estimate(_ mode: String, _ km: Double, _ budget: Bool) -> (h: Double, c: Double) {
    if mode == "plane" { return (km / 700 + 2.5, (budget ? 0.45 : 0.75) * km + (budget ? 60 : 120)) }
    if mode == "train" { return (km / (budget ? 80 : 200) + 0.3, (budget ? 0.15 : 0.42) * km + (budget ? 0 : 10)) }
    return (km / (budget ? 60 : 75), (budget ? 0.55 : 0.9) * km)
}

func hoursText(_ h: Double) -> String { h < 1 ? "\(Int((h * 60).rounded()))分钟" : String(format: "%.1f小时", h) }
let modeIcon = ["car": "🚗", "train": "🚆", "plane": "✈️"]

let presets: [(name: String, mode: String, stops: String)] = [
    ("丝路西行", "train", "西安 12-01,兰州 12-03,张掖 12-05,敦煌 12-07,吐鲁番 12-10,乌鲁木齐 12-12"),
    ("川西山水", "car", "成都 12-01,都江堰 12-03,九寨沟 12-05,峨眉山 12-08"),
    ("江南慢游", "train", "上海 12-01,苏州 12-03,杭州 12-05,乌镇 12-07,绍兴 12-08"),
    ("环游中国", "plane", "北京 12-01,西安 12-04,成都 12-07,昆明 12-10,三亚 12-14,厦门 12-18,上海 12-21"),
    ("东北冰雪", "train", "哈尔滨 12-20,长春 12-22,吉林 12-24,延吉 12-26,长白山 12-28"),
]

func itinerary(_ t: Trip) -> String {
    let names = ["car": "自驾", "train": "火车", "plane": "飞机"]
    var lines = [t.t.isEmpty ? "我的旅行" : t.t]
    for (i, o) in t.r.enumerated() {
        let day = o.d.count > 5 ? o.d.dropFirst(5).replacingOccurrences(of: "-", with: "/") + " " : ""
        let how = i == 0 ? "从 " : (names[o.m] ?? "") + "到 "
        lines.append(day + how + o.c + (o.n.isEmpty ? "" : "（\(o.n)）"))
    }
    return lines.joined(separator: "\n")
}

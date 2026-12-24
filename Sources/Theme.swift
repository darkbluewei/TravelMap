import SwiftUI

// 3.0 设计规范：珊瑚橙主色、大圆角玻璃卡片、圆体数字
enum Theme {
    static let accent = Color(red: 1.0, green: 0.42, blue: 0.29)
    static let accent2 = Color(red: 1.0, green: 0.66, blue: 0.24)
    static let gradient = LinearGradient(colors: [accent, accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
    static func modeSymbol(_ m: String) -> String { m == "plane" ? "airplane" : m == "car" ? "car.fill" : "tram.fill" }
}

extension View {
    func glass(_ radius: CGFloat = 20) -> some View {
        background(.regularMaterial, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(0.35)))
            .shadow(color: .black.opacity(0.14), radius: 18, y: 8)
    }
}

struct Arrival { let city, kind, title, food, spots, note, date: String }
struct Summary { let days, cities, km: Int; let modes: [(String, Int)] }

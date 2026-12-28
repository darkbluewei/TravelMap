import SwiftUI

// 3.0 设计规范：珊瑚橙主色、大圆角玻璃卡片、圆体数字
enum Theme {
    static let accent = Color(red: 0.91, green: 0.45, blue: 0.29)
    static let accent2 = Color(red: 0.93, green: 0.73, blue: 0.43)
    static let gradient = LinearGradient(colors: [accent, accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
    static func modeSymbol(_ m: String) -> String { m == "plane" ? "airplane" : m == "car" ? "car.fill" : "tram.fill" }
}

extension View {
    func glass(_ radius: CGFloat = 20) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(shape.fill(Color(red: 0.07, green: 0.10, blue: 0.15).opacity(0.62)))
            .background(.ultraThinMaterial, in: shape)
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.32), .white.opacity(0.04)],
                                                       startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
            .shadow(color: .black.opacity(0.28), radius: 28, y: 14)
            .environment(\.colorScheme, .dark)
    }
}

struct Arrival { let city, kind, title, food, spots, note, date: String }
struct Summary { let days, cities, km: Int; let modes: [(String, Int)] }

import SwiftUI

// 3.0 设计规范：珊瑚橙主色、大圆角玻璃卡片、圆体数字
enum Theme {
    static let accent = Color(red: 0.91, green: 0.45, blue: 0.29)
    static let accent2 = Color(red: 0.93, green: 0.73, blue: 0.43)
    static let gradient = LinearGradient(colors: [accent, accent2], startPoint: .topLeading, endPoint: .bottomTrailing)
    static func modeSymbol(_ m: String) -> String { m == "plane" ? "airplane" : m == "car" ? "car.fill" : "tram.fill" }
}

private struct ExportingKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var exporting: Bool {
        get { self[ExportingKey.self] }
        set { self[ExportingKey.self] = newValue }
    }
}

struct Glass: ViewModifier {
    let radius: CGFloat
    @Environment(\.exporting) private var exporting
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return content
            .background {
                // 离屏渲染不支持毛玻璃材质，录制时用更实的底色代替
                if exporting { shape.fill(Color(red: 0.97, green: 0.95, blue: 0.91).opacity(0.92)) }
                else {
                    ZStack {
                        shape.fill(.ultraThinMaterial)
                        shape.fill(Color(red: 1.0, green: 0.98, blue: 0.95).opacity(0.72))
                    }
                }
            }
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.35)],
                                                       startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
            .shadow(color: .black.opacity(0.14), radius: 24, y: 10)
            .environment(\.colorScheme, .light)
    }
}

extension View {
    func glass(_ radius: CGFloat = 20) -> some View { modifier(Glass(radius: radius)) }
}

struct Arrival { let city, kind, title, food, spots, note, date: String }
struct Summary { let days, cities, km: Int; let modes: [(String, Int)] }

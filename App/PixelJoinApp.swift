import SwiftUI

@main
struct PixelJoinApp: App {
    @StateObject private var model = Workspace()
    var body: some Scene {
        WindowGroup {
            StudioView(model: model)
                .tint(.pine)
                .environment(\.locale, Locale(identifier: "zh-Hans"))
        }
    }
}

extension Color {
    static let pine = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.43, green: 0.88, blue: 0.79, alpha: 1)
            : UIColor(red: 0.01, green: 0.35, blue: 0.31, alpha: 1)
    })
    static let canvas = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.06, green: 0.095, blue: 0.10, alpha: 1)
            : UIColor(red: 0.965, green: 0.97, blue: 0.947, alpha: 1)
    })
    static let ink = Color(UIColor { trait in
        trait.userInterfaceStyle == .dark ? .white : UIColor(red: 0.055, green: 0.16, blue: 0.17, alpha: 1)
    })
}

struct MainButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Color(red: 0.015, green: 0.36, blue: 0.32), in: .rect(cornerRadius: 17))
            .opacity(configuration.isPressed ? 0.73 : 1)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
    }
}

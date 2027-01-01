import SwiftUI

@main
struct BUDIVEApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(model)
                .preferredColorScheme(.dark)
                .tint(.brand)
        }
    }
}

extension Color {
    static let ink = Color(red: 0.035, green: 0.035, blue: 0.043)
    static let panel = Color(red: 0.09, green: 0.095, blue: 0.12)
    static let brand = Color(red: 0.243, green: 0.482, blue: 1)
    static let brandLight = Color(red: 0.69, green: 0.80, blue: 1)
}

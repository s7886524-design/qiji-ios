import SwiftUI

@main
struct QijiApp: App {
    var body: some Scene {
        WindowGroup {
            MainTabView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(red: 0.96, green: 0.96, blue: 0.96).ignoresSafeArea())
                .preferredColorScheme(.light)
        }
    }
}

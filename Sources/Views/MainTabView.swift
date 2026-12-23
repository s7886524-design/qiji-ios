import SwiftUI

struct MainTabView: View {
    var body: some View {
        TabView {
            MapHomeView()
                .tabItem { Label("地图", systemImage: "map") }

            OrdersPlaceholderView()
                .tabItem { Label("订单", systemImage: "doc.text.viewfinder") }

            BuildingsView()
                .tabItem { Label("楼栋", systemImage: "building.2") }

            RunView()
                .tabItem { Label("跑单", systemImage: "figure.outdoor.cycle") }
        }
        .tint(.white)
    }
}

struct OrdersPlaceholderView: View {
    var body: some View {
        EmptyModuleView(title: "订单", subtitle: "截图批量导入与离线 OCR 正在开发。", symbol: "doc.text.viewfinder")
    }
}

struct EmptyModuleView: View {
    let title: String
    let subtitle: String
    let symbol: String

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(systemName: symbol)
                    .font(.system(size: 42, weight: .light))
                    .foregroundStyle(.secondary)
                Text(title).font(.title2.weight(.semibold))
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .systemBackground))
            .navigationTitle(title)
        }
    }
}

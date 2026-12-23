import SwiftUI

struct MainTabView: View {
    var body: some View {
        TabView {
            MapHomeView()
                .tabItem {
                    Label("地图", systemImage: "map")
                }

            OrdersPlaceholderView()
                .tabItem {
                    Label("订单", systemImage: "doc.text.viewfinder")
                }

            BuildingsPlaceholderView()
                .tabItem {
                    Label("楼栋", systemImage: "building.2")
                }

            RunHistoryPlaceholderView()
                .tabItem {
                    Label("跑单", systemImage: "figure.outdoor.cycle")
                }
        }
        .tint(.white)
    }
}

struct OrdersPlaceholderView: View {
    var body: some View {
        EmptyModuleView(title: "订单", subtitle: "截图导入与离线 OCR 将在此实现。", symbol: "doc.text.viewfinder")
    }
}

struct BuildingsPlaceholderView: View {
    var body: some View {
        EmptyModuleView(title: "楼栋档案", subtitle: "按小区归类，以楼栋、入口和停车点独立建档。", symbol: "building.2")
    }
}

struct RunHistoryPlaceholderView: View {
    var body: some View {
        EmptyModuleView(title: "跑单记录", subtitle: "开始跑单后记录轨迹、到访地点和配送经验。", symbol: "point.topleft.down.curvedto.point.bottomright.up")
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

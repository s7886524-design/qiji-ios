import SwiftUI

struct MainTabView: View {
    @State private var selectedTab = 0
    @StateObject private var runRecorder = RunRecorder()

    private let pageBackground = Color(red: 0.96, green: 0.96, blue: 0.96)
    private let accent = Color(red: 0.86, green: 0.12, blue: 0.16)

    var body: some View {
        ZStack {
            // 根背景覆盖整个屏幕，包括顶部状态栏和底部 Home Indicator 安全区。
            pageBackground
                .ignoresSafeArea()

            Group {
                switch selectedTab {
                case 0: MapHomeView()
                case 1: OrdersView()
                case 2: BuildingsView()
                default: RunView(recorder: runRecorder)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 0) {
                tabButton(index: 0, title: "地图", symbol: "map.fill")
                tabButton(index: 1, title: "订单", symbol: "doc.text.viewfinder")
                tabButton(index: 2, title: "楼栋", symbol: "building.2.fill")
                tabButton(index: 3, title: "跑单", symbol: "bicycle")
            }
            .padding(.top, 9)
            .padding(.bottom, 4)
            // 导航栏背景延伸到屏幕最底部，避免 Home Indicator 后方露出黑边。
            .background {
                Color.white
                    .shadow(color: .black.opacity(0.08), radius: 12, y: -3)
                    .ignoresSafeArea(edges: .bottom)
            }
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(Color(red: 0.92, green: 0.92, blue: 0.92))
                    .frame(height: 0.5)
            }
        }
        .tint(accent)
        .background(pageBackground.ignoresSafeArea())
    }

    private func tabButton(index: Int, title: String, symbol: String) -> some View {
        Button {
            selectedTab = index
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 21, weight: selectedTab == index ? .semibold : .regular))
                    .frame(height: 23)
                Text(title)
                    .font(.system(size: 10, weight: selectedTab == index ? .semibold : .medium))
            }
            .foregroundStyle(selectedTab == index
                ? accent
                : Color(red: 0.43, green: 0.45, blue: 0.48))
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct OrdersPlaceholderView: View {
    var body: some View {
        EmptyModuleView(title: "订单", subtitle: "单张截图导入与本地 OCR。", symbol: "doc.text.viewfinder")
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
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(title)
        }
    }
}

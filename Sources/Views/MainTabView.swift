import SwiftUI

struct MainTabView: View {
    @State private var selectedTab = 0
    @StateObject private var runRecorder = RunRecorder()

    var body: some View {
        ZStack {
            QijiDesign.canvas.ignoresSafeArea()

            NavigationStack {
                Group {
                    switch selectedTab {
                    case 0: MapHomeView()
                    case 1: OrdersView()
                    case 2: BuildingsView()
                    case 3: RunView(recorder: runRecorder)
                    default: SettingsView()
                    }
                }
                .id(selectedTab)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 5) {
                tabButton(index: 0, title: "地图", symbol: "map.fill")
                tabButton(index: 1, title: "订单", symbol: "doc.text.viewfinder")
                tabButton(index: 2, title: "楼栋", symbol: "building.2.fill")
                tabButton(index: 3, title: "跑单", symbol: "bicycle")
                tabButton(index: 4, title: "设置", symbol: "gearshape")
            }
            .padding(7)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.75), lineWidth: 1))
            .shadow(color: QijiDesign.ink.opacity(0.12), radius: 20, x: 0, y: 5)
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 5)
            .background {
                QijiDesign.canvas.opacity(0.96)
                    .ignoresSafeArea(edges: .bottom)
            }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .tint(QijiDesign.blue)
        .background(QijiDesign.canvas.ignoresSafeArea())
    }

    private func tabButton(index: Int, title: String, symbol: String) -> some View {
        let isSelected = selectedTab == index
        return Button {
            guard selectedTab != index else { return }
            withAnimation(QijiDesign.spring(0.38, 0.82)) {
                selectedTab = index
            }
        } label: {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: isSelected ? .semibold : .medium))
                    .symbolEffect(.bounce.byLayer, value: isSelected)
                Text(title)
                    .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
            }
            .foregroundStyle(isSelected ? .white : QijiDesign.secondaryInk)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background {
                if isSelected {
                    Capsule()
                        .fill(QijiDesign.ink)
                        .matchedGeometryEffect(id: "selected-tab", in: tabNamespace)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(QijiPressStyle(pressedScale: 0.965))
    }

    @Namespace private var tabNamespace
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
            .background(QijiDesign.canvas)
            .navigationTitle(title)
        }
    }
}

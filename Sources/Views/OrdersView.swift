import SwiftUI
import CoreLocation
import PhotosUI

struct OrdersView: View {
    @StateObject private var store = LocalStore()
    @StateObject private var locationService = LocationService()
    @State private var selectedImage: PhotosPickerItem?
    @State private var isRecognizing = false
    @State private var errorMessage: String?
    @State private var mixedRoutePlan: MixedModeRoutePlan?
    @State private var isBuildingRoute = false
    @State private var waitingForRouteLocation = false
    @State private var editingOrder: DeliveryOrder?
    @State private var orderPendingDeletion: DeliveryOrder?
    private let routingService = MixedModeRoutingService()

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("ORDERS / ROUTING")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(1.5)
                            .foregroundStyle(QijiDesign.blue)
                        Text("配送订单")
                            .font(.system(size: 29, weight: .bold, design: .rounded))
                            .foregroundStyle(QijiDesign.ink)
                        Text("从一张截图，到楼栋级配送路线")
                            .font(.system(size: 13))
                            .foregroundStyle(QijiDesign.secondaryInk)
                    }
                    Spacer()
                    Text("\(store.orders.count) 已保存")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(QijiDesign.ink)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.white, in: Capsule())
                }

                screenshotImportCard

                if isRecognizing {
                    HStack(spacing: 12) {
                        ProgressView()
                        VStack(alignment: .leading, spacing: 3) {
                            Text("正在识别截图")
                                .font(.system(size: 14, weight: .semibold))
                            Text("在 iPhone 本地处理，不会上传图片")
                                .font(.system(size: 11))
                                .foregroundStyle(QijiDesign.secondaryInk)
                        }
                        Spacer()
                    }
                    .padding(16)
                    .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }


                VStack(alignment: .leading, spacing: 13) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("楼栋停靠点")
                                .font(.system(size: 19, weight: .bold))
                                .foregroundStyle(QijiDesign.ink)
                            Text("按小区和楼栋归并，不混合不同小区的同号楼")
                                .font(.system(size: 11))
                                .foregroundStyle(QijiDesign.secondaryInk)
                        }
                        Spacer()
                        Text("\(buildingGroups.count) 处")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(QijiDesign.blue)
                    }
                    if buildingGroups.isEmpty {
                        emptyOrdersHint("保存订单后，这里会自动整理楼栋停靠点。")
                    } else {
                        ForEach(buildingGroups) { group in
                            stopGroupCard(group)
                        }
                    }
                }

                routePlannerCard

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("已保存订单")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(QijiDesign.ink)
                        Spacer()
                        Text("\(store.orders.count) 笔")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(QijiDesign.secondaryInk)
                    }
                    if store.orders.isEmpty {
                        emptyOrdersHint("还没有订单。导入一张配送截图，核对后即可保存。")
                    } else {
                        ForEach(store.orders) { order in
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(alignment: .top) {
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(order.orderNumber.isEmpty ? "单号待补" : order.orderNumber)
                                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                                            .foregroundStyle(QijiDesign.ink)
                                        Text(order.address)
                                            .font(.system(size: 11))
                                            .foregroundStyle(QijiDesign.secondaryInk)
                                            .lineLimit(3)
                                    }
                                    Spacer(minLength: 8)
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                }
                                HStack(spacing: 9) {
                                    Spacer()
                                    Button {
                                        editingOrder = order
                                    } label: {
                                        Label("编辑", systemImage: "pencil")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(QijiDesign.blue)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            .background(QijiDesign.blue.opacity(0.09), in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                    Button {
                                        orderPendingDeletion = order
                                    } label: {
                                        Label("删除", systemImage: "trash")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(QijiDesign.coral)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            .background(QijiDesign.coral.opacity(0.09), in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(13)
                            .background(.white, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                        }
                    }
                }
            }
            .padding(.horizontal, 17)
            .padding(.top, 20)
            .padding(.bottom, 22)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(QijiDesign.canvas.ignoresSafeArea())
        .onChange(of: locationService.locationUpdateID) { _ in
            guard waitingForRouteLocation else { return }
            waitingForRouteLocation = false
            let start: CLLocationCoordinate2D?
            if let latitude = locationService.latitude, let longitude = locationService.longitude {
                start = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
            } else { start = nil }
            Task { await buildMixedRoute(start: start) }
        }
        .onChange(of: locationService.authorizationDenied) { denied in
            guard denied && waitingForRouteLocation else { return }
            waitingForRouteLocation = false
            Task { await buildMixedRoute(start: nil) }
        }
        .onChange(of: selectedImage) { _, item in
            guard let item else { return }
            Task { await importScreenshot(item) }
        }
        .alert("提示", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("知道了", role: .cancel) { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
        .sheet(item: $editingOrder) { order in
            OrderEditorSheet(order: order) { updated in
                guard store.updateOrder(updated) else {
                    errorMessage = "这个订单号已经存在，请检查后再保存。"
                    return false
                }
                mixedRoutePlan = nil
                return true
            }
        }
        .confirmationDialog(
            "确定删除这笔订单？",
            isPresented: Binding(
                get: { orderPendingDeletion != nil },
                set: { if !$0 { orderPendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("删除订单", role: .destructive) {
                if let order = orderPendingDeletion {
                    store.deleteOrder(id: order.id)
                    mixedRoutePlan = nil
                }
                orderPendingDeletion = nil
            }
            Button("取消", role: .cancel) { orderPendingDeletion = nil }
        } message: {
            Text("删除后无法恢复，订单将从停靠点和路线规划中一并移除。")
        }
    }

    private var screenshotImportCard: some View {
        PhotosPicker(selection: $selectedImage, matching: .images, photoLibrary: .shared()) {
            HStack(spacing: 15) {
                Image(systemName: "viewfinder")
                    .font(.system(size: 25, weight: .medium))
                    .frame(width: 54, height: 54)
                    .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 5) {
                    Text("导入配送截图")
                        .font(.system(size: 17, weight: .bold))
                    Text("选择一张完整订单截图 · 本地 OCR")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.78))
                }
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 15, weight: .semibold))
            }
            .foregroundStyle(.white)
            .padding(17)
            .background(
                LinearGradient(colors: [QijiDesign.ink, QijiDesign.violet], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
            )
        }
        .disabled(isRecognizing)
        .buttonStyle(QijiPressStyle(pressedScale: 0.985))
        .overlay(alignment: .bottomTrailing) {
            Text("仅单张导入")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.white.opacity(0.65))
                .padding(.trailing, 16)
                .padding(.bottom, 9)
                .allowsHitTesting(false)
        }
    }

    private func draftEditor(order: Binding<DeliveryOrder>) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text(order.wrappedValue.orderNumber.isEmpty ? "订单信息待补全" : order.wrappedValue.orderNumber)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(QijiDesign.ink)
                Spacer()
                Text("待核对")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(QijiDesign.orange)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(QijiDesign.orange.opacity(0.12), in: Capsule())
            }
            editorField("订单号", text: order.orderNumber)
            HStack(spacing: 9) {
                editorField("收货人", text: order.recipient)
                editorField("联系电话", text: order.phone)
            }
            editorField("收货地址", text: order.address)
            HStack(spacing: 9) {
                editorField("小区", text: order.community)
                editorField("楼栋", text: order.building)
            }
            HStack(spacing: 9) {
                editorField("单元 / 房号", text: order.room)
                editorField("备注", text: order.notes)
            }
            DisclosureGroup {
                TextField("识别原文", text: order.rawText, axis: .vertical)
                    .font(.system(size: 11))
                    .lineLimit(2...5)
                    .padding(10)
                    .background(QijiDesign.canvas, in: RoundedRectangle(cornerRadius: 10))
            } label: {
                Text("查看识别原文")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(QijiDesign.secondaryInk)
            }
        }
        .padding(14)
        .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func editorField(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(QijiDesign.secondaryInk)
            TextField(title, text: text)
                .font(.system(size: 12, weight: .medium))
                .textInputAutocapitalization(title == "订单号" ? .characters : .never)
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
                .background(QijiDesign.canvas, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stopGroupCard(_ group: DeliveryStopGroup) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(group.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(QijiDesign.ink)
                    Text(group.community.isEmpty ? "小区待确认" : group.community)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(QijiDesign.secondaryInk)
                }
                Spacer()
                Text("\(group.orders.count) 笔")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(QijiDesign.blue)
            }
            ForEach(group.orders) { order in
                HStack(alignment: .top, spacing: 8) {
                    Circle().fill(QijiDesign.sky).frame(width: 5, height: 5).padding(.top, 5)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(order.orderNumber.isEmpty ? "单号待补" : order.orderNumber)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(QijiDesign.ink)
                        Text([order.room, order.recipient, order.notes].filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.joined(separator: " · "))
                            .font(.system(size: 10))
                            .foregroundStyle(QijiDesign.secondaryInk)
                    }
                    Spacer(minLength: 0)
                }
            }
            if group.orders.count > 1 {
                Text("同楼栋合并停靠 · 订单独立保留")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(QijiDesign.blue)
            }
            if let building = store.matchingBuilding(communityName: group.community, buildingNumber: group.building) {
                Label(building.latitude != nil && building.longitude != nil ? "已关联楼栋档案 · 有坐标" : "已关联楼栋档案 · 待采集位置", systemImage: "building.2.crop.circle")
                    .font(.system(size: 10))
                    .foregroundStyle(QijiDesign.secondaryInk)
            } else {
                Label("楼栋档案未匹配 · 待确认", systemImage: "questionmark.circle")
                    .font(.system(size: 10))
                    .foregroundStyle(QijiDesign.orange)
            }
        }
        .padding(14)
        .background(.white, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
    }

    private var routePlannerCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("混合路线规划")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(QijiDesign.ink)
                    Text("楼栋之间骑行 · 小区内部步行")
                        .font(.system(size: 11))
                        .foregroundStyle(QijiDesign.secondaryInk)
                }
                Spacer()
                Image(systemName: "point.topleft.down.curvedto.point.bottomright.up")
                    .font(.system(size: 19))
                    .foregroundStyle(QijiDesign.blue)
            }
            Button {
                store.refresh()
                mixedRoutePlan = nil
                isBuildingRoute = true
                waitingForRouteLocation = true
                locationService.locateNow()
            } label: {
                Label("从当前位置规划路线", systemImage: "location.fill")
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .foregroundStyle(.white)
                    .background(QijiDesign.blue, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(QijiPressStyle())
            .disabled(isBuildingRoute)
            Button {
                waitingForRouteLocation = false
                store.refresh()
                Task { await buildMixedRoute(start: nil) }
            } label: {
                Label("从首个已定位楼栋开始", systemImage: "building.2")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .foregroundStyle(QijiDesign.ink)
                    .background(QijiDesign.canvas, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            }
            .buttonStyle(QijiPressStyle())
            .disabled(isBuildingRoute)
            if isBuildingRoute {
                HStack(spacing: 9) {
                    ProgressView()
                    Text("正在计算道路路线…")
                        .font(.system(size: 11))
                        .foregroundStyle(QijiDesign.secondaryInk)
                }
            }
            if let route = mixedRoutePlan {
                HStack(spacing: 18) {
                    routeMetric(formattedDistance(route.totalDistanceMeters), label: "总距离")
                    routeMetric(formattedDuration(route.totalDurationSeconds), label: "预计用时")
                    routeMetric("\(route.stopPlan.orderedStops.count)", label: "停靠点")
                }
                if route.legs.contains(where: { $0.coordinates.count >= 2 }) {
                    MixedRouteMapPreview(legs: route.legs)
                        .frame(height: 210)
                        .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 9) {
                    Text("路线顺序")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(QijiDesign.ink)
                    ForEach(route.stopPlan.orderedStops.indices, id: \.self) { index in
                        let stop = route.stopPlan.orderedStops[index]
                        HStack(spacing: 10) {
                            Text("\(index + 1)")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 23, height: 23)
                                .background(QijiDesign.ink, in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(stop.group.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(QijiDesign.ink)
                                Text("\(stop.group.orders.count) 笔订单").font(.system(size: 10)).foregroundStyle(QijiDesign.secondaryInk)
                            }
                            Spacer()
                            Text(stop.entrance?.name ?? "默认楼栋点")
                                .font(.system(size: 10))
                                .foregroundStyle(QijiDesign.secondaryInk)
                        }
                    }
                }
                if !route.legs.isEmpty {
                    Divider().overlay(QijiDesign.ink.opacity(0.08))
                    Text("分段导航")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(QijiDesign.ink)
                    ForEach(route.legs) { leg in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 7) {
                                Image(systemName: leg.mode.symbol)
                                    .foregroundStyle(leg.mode.title.contains("步行") ? .green : QijiDesign.blue)
                                Text(leg.mode.title).font(.system(size: 11, weight: .semibold))
                                Text("\(formattedDistance(leg.distanceMeters)) · \(formattedDuration(leg.durationSeconds))")
                                    .font(.system(size: 10))
                                    .foregroundStyle(QijiDesign.secondaryInk)
                            }
                            Text("\(leg.fromTitle) → \(leg.toTitle)")
                                .font(.system(size: 10))
                                .foregroundStyle(QijiDesign.secondaryInk)
                            ForEach(Array(leg.instructions.prefix(4).enumerated()), id: \.offset) { _, instruction in
                                Text(instruction)
                                    .font(.system(size: 10))
                                    .foregroundStyle(QijiDesign.secondaryInk)
                            }
                        }
                        .padding(.vertical, 5)
                    }
                }
            }
            if !routeUnlocatedGroups.isEmpty {
                Text("待定位 · \(routeUnlocatedGroups.count) 处")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(QijiDesign.orange)
                ForEach(routeUnlocatedGroups) { group in
                    Label(group.title, systemImage: "mappin.slash.circle")
                        .font(.system(size: 10))
                        .foregroundStyle(QijiDesign.secondaryInk)
                }
            }
        }
        .padding(15)
        .background(.white, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
    }

    private func routeMetric(_ value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(QijiDesign.ink)
            Text(label).font(.system(size: 10, weight: .medium)).foregroundStyle(QijiDesign.secondaryInk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func emptyOrdersHint(_ message: String) -> some View {
        Text(message)
            .font(.system(size: 12))
            .foregroundStyle(QijiDesign.secondaryInk)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }


    private var buildingGroups: [DeliveryStopGroup] {
        DeliveryStopGroup.make(from: store.orders)
    }

    private var routeUnlocatedGroups: [DeliveryStopGroup] {
        let start: CLLocationCoordinate2D?
        if let latitude = locationService.latitude, let longitude = locationService.longitude {
            start = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        } else {
            start = nil
        }
        return DeliveryRoutePlan.build(groups: buildingGroups, store: store, start: start).unlocatedGroups
    }

    private func formattedDistance(_ meters: Double) -> String {
        if meters >= 1000 { return String(format: "%.1f 公里", meters / 1000) }
        return "\(Int(meters.rounded())) 米"
    }

    private func formattedDuration(_ seconds: Double) -> String {
        let minutes = max(1, Int((seconds / 60).rounded()))
        if minutes >= 60 { return "\(minutes / 60) 小时 \(minutes % 60) 分" }
        return "\(minutes) 分钟"
    }

    @MainActor
    private func buildMixedRoute(start: CLLocationCoordinate2D?) async {
        isBuildingRoute = true
        defer { isBuildingRoute = false }
        let stopPlan = DeliveryRoutePlan.build(groups: buildingGroups, store: store, start: start)
        guard !stopPlan.orderedStops.isEmpty else {
            errorMessage = "没有可用于规划的楼栋坐标。请先在楼栋档案中采集位置。"
            return
        }
        do {
            mixedRoutePlan = try await routingService.build(stopPlan: stopPlan, start: start)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func importScreenshot(_ item: PhotosPickerItem) async {
        isRecognizing = true
        defer { isRecognizing = false }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                throw NSError(domain: "QijiImport", code: 2, userInfo: [NSLocalizedDescriptionKey: "读取截图失败，请重新选择。"])
            }
            let result = try await OrderOCRService.recognize(in: data)
            guard !result.isEmpty else {
                errorMessage = "没有识别到有效的订单号和收货地址，请换一张清晰完整的截图。"
                return
            }
            let previousCount = store.orders.count
            store.saveOrders(result)
            let importedCount = store.orders.count - previousCount
            if importedCount > 0 {
                errorMessage = "成功导入 \(importedCount) 笔订单，已自动保存。"
            } else {
                errorMessage = "识别到 \(result.count) 笔订单，但订单号均已存在，没有重复导入。"
            }
            selectedImage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}


private struct OrderEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let order: DeliveryOrder
    let onSave: (DeliveryOrder) -> Bool

    @State private var orderNumber: String
    @State private var address: String
    @State private var validationMessage: String?

    init(order: DeliveryOrder, onSave: @escaping (DeliveryOrder) -> Bool) {
        self.order = order
        self.onSave = onSave
        _orderNumber = State(initialValue: order.orderNumber)
        _address = State(initialValue: order.address)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("订单号")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(QijiDesign.secondaryInk)
                    TextField("输入订单号", text: $orderNumber)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .font(.system(size: 15, weight: .medium))
                        .padding(14)
                        .background(.white, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("收货地址")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(QijiDesign.secondaryInk)
                    TextField("输入完整收货地址", text: $address, axis: .vertical)
                        .lineLimit(3...6)
                        .font(.system(size: 15))
                        .padding(14)
                        .background(.white, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
                if let validationMessage {
                    Text(validationMessage)
                        .font(.system(size: 12))
                        .foregroundStyle(QijiDesign.coral)
                }
                Spacer(minLength: 0)
            }
            .padding(18)
            .background(QijiDesign.canvas.ignoresSafeArea())
            .navigationTitle("编辑订单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let cleanAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !cleanAddress.isEmpty else {
                            validationMessage = "请填写收货地址。"
                            return
                        }
                        var updated = order
                        updated.orderNumber = orderNumber.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.address = cleanAddress
                        if onSave(updated) { dismiss() }
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

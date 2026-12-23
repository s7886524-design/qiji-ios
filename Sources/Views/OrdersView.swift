import SwiftUI
import CoreLocation
import PhotosUI

struct OrdersView: View {
    @StateObject private var store = LocalStore()
    @StateObject private var locationService = LocationService()
    @State private var selectedImage: PhotosPickerItem?
    @State private var drafts: [DeliveryOrder] = []
    @State private var isRecognizing = false
    @State private var errorMessage: String?
    @State private var showSaved = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    PhotosPicker(selection: $selectedImage, matching: .images, photoLibrary: .shared()) {
                        Label("选择一张配送截图", systemImage: "photo.on.rectangle.angled")
                            .font(.headline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 8)
                    }
                    .disabled(isRecognizing)
                    Text("只选择一张截图。识别在 iPhone 本地完成，不会上传图片。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if isRecognizing {
                    Section {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("正在识别截图中的订单文字…")
                        }
                    }
                }

                if !drafts.isEmpty {
                    Section {
                        Text("识别结果需要你核对。订单号可能因截图清晰度而识别不完整，地址和楼栋请按实际信息修正。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        ForEach($drafts) { $order in
                            VStack(alignment: .leading, spacing: 10) {
                                TextField("订单号（可手动补充）", text: $order.orderNumber)
                                    .font(.headline)
                                    .textInputAutocapitalization(.characters)
                                HStack {
                                    TextField("收货人", text: $order.recipient)
                                    TextField("联系电话", text: $order.phone)
                                }
                                TextField("收货地址", text: $order.address)
                                HStack {
                                    TextField("小区", text: $order.community)
                                    TextField("楼栋", text: $order.building)
                                }
                                HStack {
                                    TextField("单元/房号", text: $order.room)
                                    TextField("备注", text: $order.notes)
                                }
                                TextField("识别原文（可用于核对）", text: $order.rawText, axis: .vertical)
                                    .font(.caption)
                                    .lineLimit(2...5)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 6)
                        }
                        Button {
                            store.saveOrders(drafts)
                            drafts.removeAll()
                            selectedImage = nil
                            showSaved = true
                        } label: {
                            Label("确认保存订单", systemImage: "checkmark.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .disabled(!drafts.contains(where: { !$0.orderNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !$0.address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !$0.rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }))
                    }
                }

                Section("楼栋路线排序") {
                    Button {
                        store.refresh()
                        locationService.locateNow()
                    } label: {
                        Label("获取当前位置并排序", systemImage: "location.circle.fill")
                    }
                    if !routePlan.orderedStops.isEmpty {
                        Text(routePlan.usedCurrentLocation
                             ? "从当前位置出发，按楼栋坐标的直线距离逐站排序。"
                             : "未取得当前位置，先按楼栋名称确定首站，再按直线距离排序。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        ForEach(routePlan.orderedStops.indices, id: \.self) { index in
                            let stop = routePlan.orderedStops[index]
                            HStack(spacing: 10) {
                                Text("\(index + 1)")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 24, height: 24)
                                    .background(Color.accentColor, in: Circle())
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(stop.group.title).font(.subheadline.weight(.semibold))
                                    Text("\(stop.group.orders.count) 笔订单")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(stop.building.verification == .verified ? "已核实" : "待复核")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Text("楼栋间直线距离约 \(formattedDistance(routePlan.totalStraightLineMeters))。这不是道路导航距离，未接入道路可通行性前请以实际路况为准。")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("先为楼栋档案采集坐标，才能生成路线顺序。未定位的楼栋不会被虚构坐标。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if !routePlan.unlocatedGroups.isEmpty {
                        Divider()
                        Text("待定位 · \(routePlan.unlocatedGroups.count) 处")
                            .font(.caption.weight(.semibold))
                        ForEach(routePlan.unlocatedGroups) { group in
                            Label(group.title, systemImage: "mappin.slash.circle")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("楼栋配送点预览 · \(buildingGroups.count) 处") {
                    if store.orders.isEmpty {
                        Text("保存订单后，系统会按小区和楼栋合并停靠点；信息不足的订单会独立保留，避免把不同小区的同号楼栋误合并。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(buildingGroups) { group in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(alignment: .firstTextBaseline) {
                                    Text(group.title).font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text("\(group.orders.count) 笔订单")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.secondary)
                                }
                                ForEach(group.orders) { order in
                                    HStack(alignment: .top, spacing: 8) {
                                        Circle()
                                            .fill(.secondary.opacity(0.65))
                                            .frame(width: 5, height: 5)
                                            .padding(.top, 5)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(order.orderNumber.isEmpty ? "单号待补" : order.orderNumber)
                                                .font(.caption.weight(.medium))
                                            Text([order.room, order.recipient, order.notes]
                                                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                                                .joined(separator: " · "))
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                                if group.orders.count > 1 {
                                    Text("同一楼栋合并为一个停靠点，订单信息分别保留")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                if let building = store.matchingBuilding(
                                    communityName: group.community,
                                    buildingNumber: group.building
                                ) {
                                    Label(
                                        building.latitude != nil && building.longitude != nil
                                            ? "已关联楼栋档案 · 有坐标"
                                            : "已关联楼栋档案 · 待采集位置",
                                        systemImage: "building.2.crop.circle"
                                    )
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                } else {
                                    Label("楼栋档案未匹配 · 待确认", systemImage: "questionmark.circle")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 5)
                        }
                    }
                }

                Section("已保存订单 · \(store.orders.count)") {
                    if store.orders.isEmpty {
                        Text("还没有订单。导入截图后，核对并保存。")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.orders) { order in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(order.orderNumber).font(.headline)
                                Text([order.community, order.building, order.room, order.address].filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("订单")
            .onChange(of: selectedImage) { item in
                guard let item else { return }
                Task { await importScreenshot(item) }
            }
            .alert("提示", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("知道了", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            .alert("保存完成", isPresented: $showSaved) {
                Button("好", role: .cancel) {}
            } message: {
                Text("新订单已保存在本机。重复订单号会自动跳过。")
            }
        }
    }


    private var buildingGroups: [DeliveryStopGroup] {
        DeliveryStopGroup.make(from: store.orders)
    }

    private var routePlan: DeliveryRoutePlan {
        let start: CLLocationCoordinate2D?
        if let latitude = locationService.latitude, let longitude = locationService.longitude {
            start = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        } else {
            start = nil
        }
        return DeliveryRoutePlan.build(groups: buildingGroups, store: store, start: start)
    }

    private func formattedDistance(_ meters: Double) -> String {
        if meters >= 1000 { return String(format: "%.1f 公里", meters / 1000) }
        return "\(Int(meters.rounded())) 米"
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
                errorMessage = "没有识别到可用文字。请确认截图完整清晰，或手动填写订单信息。"
                return
            }
            drafts = result
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

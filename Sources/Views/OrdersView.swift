import SwiftUI
import PhotosUI

struct OrdersView: View {
    @StateObject private var store = LocalStore()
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
                                TextField("订单号（必填）", text: $order.orderNumber)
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
                        .disabled(!drafts.contains(where: { !$0.orderNumber.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }))
                    }
                }

                Section("楼栋配送点预览") {
                    if store.orders.isEmpty {
                        Text("保存订单后，会按小区和楼栋合并配送点；未填写楼栋的订单会单独列出。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(buildingGroups) { group in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(group.title).font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text("\(group.orders.count) 笔")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.secondary)
                                }
                                Text(group.orders.map(\.orderNumber).joined(separator: "、"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 3)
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


    private struct BuildingOrderGroup: Identifiable {
        let id: String
        let title: String
        let orders: [DeliveryOrder]
    }

    private var buildingGroups: [BuildingOrderGroup] {
        var grouped: [String: [DeliveryOrder]] = [:]
        var titles: [String: String] = [:]
        for order in store.orders {
            let community = order.community.trimmingCharacters(in: .whitespacesAndNewlines)
            let building = order.building.trimmingCharacters(in: .whitespacesAndNewlines)
            let key: String
            let title: String
            if !building.isEmpty {
                key = community + "|" + building
                title = [community, building].filter { !$0.isEmpty }.joined(separator: " · ")
            } else {
                key = "unassigned|" + order.id.uuidString
                title = "待补充楼栋 · \(order.orderNumber)"
            }
            grouped[key, default: []].append(order)
            titles[key] = title
        }
        return grouped.keys.sorted().compactMap { key in
            guard let orders = grouped[key], let title = titles[key] else { return nil }
            return BuildingOrderGroup(id: key, title: title, orders: orders)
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
                errorMessage = "没有识别到明确的订单编号。请确认截图完整清晰，或稍后手动录入订单。"
                return
            }
            drafts = result
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

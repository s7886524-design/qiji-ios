import SwiftUI

struct BuildingsView: View {
    @StateObject private var store = LocalStore()
    @StateObject private var locationService = LocationService()
    @State private var pendingBuildingID: UUID?
    @State private var pendingEntranceBuildingID: UUID?
    @State private var pendingEntranceKind: BuildingEntrance.Kind?
    @State private var showLocationError = false
    @State private var locationErrorMessage = "请在 iPhone 设置中允许骑迹使用位置，然后回到楼栋档案重试。"
    @State private var communityName = ""
    @State private var selectedCommunityID: UUID?
    @State private var buildingNumber = ""
    @State private var showCommunityField = false
    @State private var showBuildingField = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if store.communities.isEmpty {
                        Text("先添加一个小区，再登记其中的楼栋。")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(store.communities) { community in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(community.name).font(.headline)
                            let items = store.buildings.filter { $0.communityID == community.id }
                            Text("\(items.count) 栋已登记")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            ForEach(items) { building in
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Image(systemName: "building.2")
                                        Text(building.buildingNumber)
                                        Spacer()
                                        Text(statusText(building.verification))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(building.latitude != nil && building.longitude != nil
                                                 ? "已保存楼栋坐标 · \(statusText(building.verification))"
                                                 : "尚未采集坐标")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                            if let latitude = building.latitude, let longitude = building.longitude {
                                                Text(String(format: "%.6f, %.6f", latitude, longitude))
                                                    .font(.system(size: 10, design: .monospaced))
                                                    .foregroundStyle(.tertiary)
                                            }
                                        }
                                        Spacer()
                                        Button {
                                            pendingEntranceBuildingID = nil
                                            pendingEntranceKind = nil
                                            pendingBuildingID = building.id
                                            locationService.locateNow()
                                        } label: {
                                            Label(building.latitude != nil ? "重新校准" : "采集楼栋", systemImage: "location")
                                                .font(.caption)
                                        }
                                    }
                                    let buildingEntrances = store.entrances.filter { $0.buildingID == building.id }
                                    ForEach(buildingEntrances) { entrance in
                                        HStack(spacing: 7) {
                                            Image(systemName: entranceSymbol(entrance.kind))
                                                .foregroundStyle(Color(red: 0.86, green: 0.12, blue: 0.16))
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(entrance.name)
                                                    .font(.caption.weight(.medium))
                                                Text(String(format: "%.5f, %.5f", entrance.latitude, entrance.longitude))
                                                    .font(.system(size: 10, design: .monospaced))
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        .padding(.leading, 22)
                                    }
                                    Menu {
                                        Button {
                                            beginEntranceCapture(building.id, kind: .pedestrian)
                                        } label: {
                                            Label("记录步行入口", systemImage: "figure.walk")
                                        }
                                        Button {
                                            beginEntranceCapture(building.id, kind: .vehicle)
                                        } label: {
                                            Label("记录车辆入口", systemImage: "car")
                                        }
                                        Button {
                                            beginEntranceCapture(building.id, kind: .undergroundGarage)
                                        } label: {
                                            Label("记录地库入口", systemImage: "parkingsign.circle")
                                        }
                                        Button {
                                            beginEntranceCapture(building.id, kind: .parking)
                                        } label: {
                                            Label("记录停车点", systemImage: "parkingsign")
                                        }
                                    } label: {
                                        Label("记录入口 / 停车点", systemImage: "mappin.and.ellipse")
                                            .font(.caption)
                                    }
                                    .padding(.leading, 22)
                                }
                                .padding(.vertical, 5)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    Text("小区与楼栋")
                }

                Section {
                    Button {
                        showCommunityField = true
                    } label: {
                        Label("添加小区", systemImage: "plus")
                    }
                    Button {
                        showBuildingField = true
                    } label: {
                        Label("给小区添加楼栋", systemImage: "building.2.crop.circle")
                    }
                    .disabled(store.communities.isEmpty)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Color(red: 0.96, green: 0.96, blue: 0.96))
            .navigationTitle("楼栋档案")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: locationService.locationUpdateID) { _ in
                guard let latitude = locationService.latitude,
                      let longitude = locationService.longitude else { return }

                if let buildingID = pendingEntranceBuildingID,
                   let kind = pendingEntranceKind {
                    guard let accuracy = locationService.horizontalAccuracy, accuracy <= 35 else {
                        pendingEntranceBuildingID = nil
                        pendingEntranceKind = nil
                        locationErrorMessage = "当前位置精度不足（需要 35 米以内）。请靠近入口或停车点，等待定位稳定后再采集。"
                        showLocationError = true
                        return
                    }
                    store.addEntrance(
                        buildingID: buildingID,
                        name: entranceName(kind),
                        kind: kind,
                        coordinate: (latitude, longitude)
                    )
                    pendingEntranceBuildingID = nil
                    pendingEntranceKind = nil
                    return
                }

                if let buildingID = pendingBuildingID {
                    guard let accuracy = locationService.horizontalAccuracy, accuracy <= 35 else {
                        pendingBuildingID = nil
                        locationErrorMessage = "当前 GPS 精度不足（需要 35 米以内）。楼栋位置偏差通常来自定位漂移，请在楼栋旁空旷处等待定位稳定，再点“重新校准”。"
                        showLocationError = true
                        return
                    }
                    store.updateBuildingCoordinate(buildingID: buildingID, latitude: latitude, longitude: longitude)
                    pendingBuildingID = nil
                }
            }
            .onChange(of: locationService.authorizationDenied) { denied in
                if denied {
                    pendingBuildingID = nil
                    pendingEntranceBuildingID = nil
                    pendingEntranceKind = nil
                    locationErrorMessage = "请在 iPhone 设置中允许骑迹使用位置，然后回到楼栋档案重试。"
                    showLocationError = true
                }
            }
            .alert("定位不可用", isPresented: $showLocationError) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text(locationErrorMessage)
            }
            .alert("添加小区", isPresented: $showCommunityField) {
                TextField("小区名称", text: $communityName)
                Button("取消", role: .cancel) { communityName = "" }
                Button("保存") {
                    store.addCommunity(name: communityName)
                    communityName = ""
                }
            }
            .confirmationDialog("选择所属小区", isPresented: $showBuildingField, titleVisibility: .visible) {
                ForEach(store.communities) { community in
                    Button(community.name) { selectedCommunityID = community.id }
                }
            }
            .alert("添加楼栋", isPresented: Binding(
                get: { selectedCommunityID != nil },
                set: { if !$0 { selectedCommunityID = nil; buildingNumber = "" } }
            )) {
                TextField("楼栋号，例如 3栋", text: $buildingNumber)
                Button("取消", role: .cancel) { selectedCommunityID = nil; buildingNumber = "" }
                Button("保存") {
                    if let id = selectedCommunityID { store.addBuilding(communityID: id, number: buildingNumber) }
                    selectedCommunityID = nil
                    buildingNumber = ""
                }
            }
        }
    }

    private func beginEntranceCapture(_ buildingID: UUID, kind: BuildingEntrance.Kind) {
        pendingBuildingID = nil
        pendingEntranceBuildingID = buildingID
        pendingEntranceKind = kind
        locationService.locateNow()
    }

    private func entranceName(_ kind: BuildingEntrance.Kind) -> String {
        switch kind {
        case .pedestrian: return "步行入口"
        case .vehicle: return "车辆入口"
        case .undergroundGarage: return "地库入口"
        case .parking: return "停车点"
        }
    }

    private func entranceSymbol(_ kind: BuildingEntrance.Kind) -> String {
        switch kind {
        case .pedestrian: return "figure.walk"
        case .vehicle: return "car"
        case .undergroundGarage: return "parkingsign.circle"
        case .parking: return "parkingsign"
        }
    }

    private func statusText(_ status: DeliveryBuilding.Verification) -> String {
        switch status {
        case .verified: return "已核实"
        case .mapFootprintOnly: return "仅有建筑轮廓"
        case .needsReview: return "待核实"
        case .userCorrected: return "人工确认"
        }
    }
}

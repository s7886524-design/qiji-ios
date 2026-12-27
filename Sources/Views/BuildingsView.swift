import SwiftUI


private enum ImportFileError: LocalizedError {
    case unreadable

    var errorDescription: String? {
        switch self {
        case .unreadable:
            return "系统没有返回文件内容。请将文件先保存到 iPhone「文件」App 的“我的 iPhone”目录，再重新导入。"
        }
    }
}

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
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("楼栋档案")
                            .font(.system(size: 29, weight: .bold, design: .rounded))
                            .foregroundStyle(QijiDesign.ink)
                    }
                    Spacer()
                    Menu {
                        Button { showCommunityField = true } label: {
                            Label("新建小区", systemImage: "plus")
                        }
                        Button { showBuildingField = true } label: {
                            Label("添加楼栋", systemImage: "building.2")
                        }
                        .disabled(store.communities.isEmpty)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(QijiDesign.ink, in: Circle())
                    }
                }

                HStack(spacing: 0) {
                    archiveMetric("\(store.communities.count)", label: "小区")
                    Rectangle().fill(QijiDesign.ink.opacity(0.08)).frame(width: 1, height: 34)
                    archiveMetric("\(store.buildings.count)", label: "登记楼栋")
                    Rectangle().fill(QijiDesign.ink.opacity(0.08)).frame(width: 1, height: 34)
                    archiveMetric("\(store.buildings.filter { $0.latitude != nil && $0.longitude != nil }.count)", label: "已定位")
                }
                .padding(.vertical, 18)
                .background(.white, in: RoundedRectangle(cornerRadius: 21, style: .continuous))

                Text("小区与楼栋")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(QijiDesign.ink)

                if store.communities.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "building.2.crop.circle")
                            .font(.system(size: 34, weight: .light))
                            .foregroundStyle(QijiDesign.blue)
                        Text("从常配送的小区开始")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(QijiDesign.ink)
                        Text("添加小区后，可以登记楼栋中心、步行入口、车行入口和停车点。")
                            .font(.system(size: 12))
                            .foregroundStyle(QijiDesign.secondaryInk)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 34)
                    .padding(.horizontal, 22)
                    .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                } else {
                    ForEach(store.communities) { community in
                        communitySection(community)
                    }
                }

            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 22)
        }
        .background(QijiDesign.canvas.ignoresSafeArea())
        .onChange(of: locationService.locationUpdateID) { _ in
            guard let latitude = locationService.latitude, let longitude = locationService.longitude else { return }
            if let buildingID = pendingEntranceBuildingID, let kind = pendingEntranceKind {
                guard let accuracy = locationService.horizontalAccuracy, accuracy <= 35 else {
                    pendingEntranceBuildingID = nil
                    pendingEntranceKind = nil
                    locationErrorMessage = "当前位置精度不足（需要 35 米以内）。请靠近入口或停车点，等待定位稳定后再采集。"
                    showLocationError = true
                    return
                }
                store.addEntrance(buildingID: buildingID, name: entranceName(kind), kind: kind, coordinate: (latitude, longitude))
                pendingEntranceBuildingID = nil
                pendingEntranceKind = nil
                return
            }
            if let buildingID = pendingBuildingID {
                guard let accuracy = locationService.horizontalAccuracy, accuracy <= 35 else {
                    pendingBuildingID = nil
                    locationErrorMessage = "当前 GPS 精度不足（需要 35 米以内）。请在楼栋旁等待定位稳定后再采集。"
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
        } message: { Text(locationErrorMessage) }
        .alert("添加小区", isPresented: $showCommunityField) {
            TextField("小区名称", text: $communityName)
            Button("取消", role: .cancel) { communityName = "" }
            Button("保存") { store.addCommunity(name: communityName); communityName = "" }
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

    private func archiveMetric(_ value: String, label: String) -> some View {
        VStack(spacing: 5) {
            Text(value).font(.system(size: 22, weight: .bold, design: .rounded)).monospacedDigit().foregroundStyle(QijiDesign.ink)
            Text(label).font(.system(size: 10, weight: .medium)).foregroundStyle(QijiDesign.secondaryInk)
        }
        .frame(maxWidth: .infinity)
    }

    private func communitySection(_ community: ResidentialCommunity) -> some View {
        let items = store.buildings.filter { $0.communityID == community.id }
        return VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(community.name).font(.system(size: 16, weight: .bold)).foregroundStyle(QijiDesign.ink)
                    Text("\(items.count) 栋楼 · \(items.filter { $0.latitude != nil }.count) 栋已定位")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(QijiDesign.secondaryInk)
                }
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(QijiDesign.blue)
            }
            if items.isEmpty {
                Text("还没有登记楼栋")
                    .font(.system(size: 12)).foregroundStyle(QijiDesign.secondaryInk)
                    .padding(.vertical, 5)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible(), spacing: 9)], spacing: 9) {
                    ForEach(items) { building in
                        buildingTile(building)
                    }
                }
            }
        }
        .padding(15)
        .background(.white, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
    }

    private func buildingTile(_ building: DeliveryBuilding) -> some View {
        let entrances = store.entrances.filter { $0.buildingID == building.id }
        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top) {
                Image(systemName: "building.2.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(QijiDesign.blue)
                Spacer()
                Circle().fill(building.latitude != nil ? Color.green : QijiDesign.orange).frame(width: 7, height: 7)
            }
            Text(building.buildingNumber)
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .foregroundStyle(QijiDesign.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(statusText(building.verification))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(QijiDesign.secondaryInk)
            Menu {
                Button {
                    pendingEntranceBuildingID = nil
                    pendingEntranceKind = nil
                    pendingBuildingID = building.id
                    locationService.locateNow()
                } label: {
                    Label(building.latitude == nil ? "采集楼栋位置" : "更新楼栋位置", systemImage: "scope")
                }
                Divider()
                Button { beginEntranceCapture(building.id, kind: .pedestrian) } label: { Label("步行入口", systemImage: "figure.walk") }
                Button { beginEntranceCapture(building.id, kind: .vehicle) } label: { Label("车辆入口", systemImage: "car") }
                Button { beginEntranceCapture(building.id, kind: .undergroundGarage) } label: { Label("地库入口", systemImage: "parkingsign.circle") }
                Button { beginEntranceCapture(building.id, kind: .parking) } label: { Label("停车点", systemImage: "parkingsign") }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "ellipsis")
                    Text("管理")
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(QijiDesign.secondaryInk)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(QijiDesign.ink.opacity(0.06), in: Capsule())
            }
            if !entrances.isEmpty {
                Text("\(entrances.count) 个入口 / 停车点")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(QijiDesign.secondaryInk)
            }
        }
        .padding(12)
        .background(QijiDesign.canvas.opacity(0.72), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(QijiDesign.ink.opacity(0.035), lineWidth: 1))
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

import SwiftUI
import UniformTypeIdentifiers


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
    @State private var showGeoJSONImporter = false
    @State private var importAlert = false
    @State private var importMessage = ""

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("DELIVERY DATABASE")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .tracking(1.5)
                            .foregroundStyle(QijiDesign.blue)
                        Text("楼栋档案")
                            .font(.system(size: 29, weight: .bold, design: .rounded))
                            .foregroundStyle(QijiDesign.ink)
                        Text("管理小区、楼栋位置与配送入口")
                            .font(.system(size: 13))
                            .foregroundStyle(QijiDesign.secondaryInk)
                    }
                    Spacer()
                    Button { showGeoJSONImporter = true } label: {
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(QijiDesign.ink)
                            .frame(width: 46, height: 46)
                            .background(.white, in: Circle())
                    }
                    .buttonStyle(QijiPressStyle())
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

                HStack(spacing: 10) {
                    Button { showCommunityField = true } label: {
                        Label("新建小区", systemImage: "plus")
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .foregroundStyle(.white)
                            .background(QijiDesign.ink, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    }
                    .buttonStyle(QijiPressStyle())
                    Button { showBuildingField = true } label: {
                        Label("添加楼栋", systemImage: "building.2")
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .foregroundStyle(QijiDesign.ink)
                            .background(.white, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    }
                    .buttonStyle(QijiPressStyle())
                    .disabled(store.communities.isEmpty)
                }

                HStack {
                    Text("我的配送区域")
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(QijiDesign.ink)
                    Spacer()
                    Text("\(store.communities.count) 个小区")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(QijiDesign.secondaryInk)
                }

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

                VStack(alignment: .leading, spacing: 8) {
                    Text("数据导入")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(QijiDesign.ink)
                    Button { showGeoJSONImporter = true } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "map")
                                .font(.system(size: 18))
                                .foregroundStyle(QijiDesign.blue)
                                .frame(width: 40, height: 40)
                                .background(QijiDesign.blue.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
                            VStack(alignment: .leading, spacing: 3) {
                                Text("导入小区 / 楼栋轮廓")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(QijiDesign.ink)
                                Text("GeoJSON · WGS84 坐标")
                                    .font(.system(size: 11))
                                    .foregroundStyle(QijiDesign.secondaryInk)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(QijiDesign.secondaryInk)
                        }
                        .padding(13)
                        .background(.white, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                    }
                    .buttonStyle(QijiPressStyle())
                }
            }
            .padding(.horizontal, 17)
            .padding(.top, 20)
            .padding(.bottom, 22)
        }
        .background(QijiDesign.canvas.ignoresSafeArea())
        .fileImporter(
            isPresented: $showGeoJSONImporter,
            allowedContentTypes: [.json, UTType(filenameExtension: "geojson") ?? .json, .data],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else {
                    importMessage = "没有选中文件，请重新选择 GeoJSON 文件。"
                    importAlert = true
                    return
                }

                let hasSecurityScope = url.startAccessingSecurityScopedResource()
                defer {
                    if hasSecurityScope {
                        url.stopAccessingSecurityScopedResource()
                    }
                }

                do {
                    var coordinatedData: Data?
                    var coordinationError: NSError?
                    let coordinator = NSFileCoordinator(filePresenter: nil)
                    coordinator.coordinate(
                        readingItemAt: url,
                        options: .withoutChanges,
                        error: &coordinationError
                    ) { readableURL in
                        coordinatedData = try? Data(contentsOf: readableURL)
                    }

                    if let coordinationError {
                        throw coordinationError
                    }
                    guard let data = coordinatedData, !data.isEmpty else {
                        throw ImportFileError.unreadable
                    }

                    let counts = try store.importGeoJSON(data)
                    importMessage = """
                    导入成功：\(url.lastPathComponent)

                    本次新增：\(counts.communities) 个小区、\(counts.buildings) 栋楼栋
                    更新已有：\(counts.updatedCommunities) 个小区、\(counts.updatedBuildings) 栋楼栋

                    当前档案：\(store.communities.count) 个小区、\(store.buildings.count) 栋楼栋。
                    """
                } catch {
                    importMessage = """
                    导入失败：\(url.lastPathComponent)

                    \(error.localizedDescription)

                    请确认文件是 GeoJSON（WGS84 坐标），且包含小区名称、楼栋号及 Polygon / MultiPolygon 轮廓。
                    """
                }
                importAlert = true

            case .failure(let error):
                importMessage = "读取所选文件失败：\(error.localizedDescription)"
                importAlert = true
            }
        }
        .alert("楼栋数据导入结果", isPresented: $importAlert) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(importMessage)
        }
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
            HStack(spacing: 5) {
                Button {
                    pendingEntranceBuildingID = nil
                    pendingEntranceKind = nil
                    pendingBuildingID = building.id
                    locationService.locateNow()
                } label: {
                    Image(systemName: building.latitude == nil ? "location" : "scope")
                        .frame(maxWidth: .infinity).frame(height: 32)
                        .background(QijiDesign.blue.opacity(0.09), in: RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(QijiPressStyle())
                Menu {
                    Button { beginEntranceCapture(building.id, kind: .pedestrian) } label: { Label("步行入口", systemImage: "figure.walk") }
                    Button { beginEntranceCapture(building.id, kind: .vehicle) } label: { Label("车辆入口", systemImage: "car") }
                    Button { beginEntranceCapture(building.id, kind: .undergroundGarage) } label: { Label("地库入口", systemImage: "parkingsign.circle") }
                    Button { beginEntranceCapture(building.id, kind: .parking) } label: { Label("停车点", systemImage: "parkingsign") }
                } label: {
                    Image(systemName: "mappin.and.ellipse")
                        .frame(maxWidth: .infinity).frame(height: 32)
                        .background(QijiDesign.ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(QijiDesign.ink)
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

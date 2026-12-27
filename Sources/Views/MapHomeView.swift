import SwiftUI
import CoreLocation
import MapboxMaps
import MapKit
import UIKit

struct MapBuildingLabel: Identifiable {
    let id: String
    let number: String
    let coordinate: CLLocationCoordinate2D
    let isEntrance: Bool
    let entranceKind: BuildingEntrance.Kind?
    let isEditable: Bool
}

struct MapPolygonLabel: Identifiable {
    let id: String
    let coordinates: [[Double]]
    let kind: Kind
    enum Kind { case community, building }
}

struct MapHomeView: View {
    @State private var area = DeliveryArea()
    @StateObject private var locationService = LocationService()
    @StateObject private var store = LocalStore()
    @StateObject private var offlineMapService = OfflineMapService()
    @State private var showOfflineMap = false
    @State private var showLocationDenied = false
    @State private var drawerExpanded = false
    @State private var is3D = false
    @State private var cameraResetID = 0
    @State private var selectedFilter = "全部定位"
    @State private var selectedBuildingID: UUID?
    @State private var editBuildingNumber = ""
    @State private var searchText = ""
    @FocusState private var isPlaceSearchFocused: Bool
    @State private var placeResults: [MapPlaceResult] = []
    @State private var isSearchingPlaces = false
    @State private var routeLegs: [MixedModeRouteLeg] = []
    @State private var routeMessage = ""
    @State private var selectedPlaceTitle = ""
    @State private var selectedPlaceCoordinate: CLLocationCoordinate2D?

    private let placeSearchService = MapPlaceSearchService()
    private let mixedRoutingService = MixedModeRoutingService()

    private let filters = ["全部定位", "已定位", "已采集"]

    private var visibleBuildings: [DeliveryBuilding] {
        switch selectedFilter {
        case "已定位":
            return store.buildings.filter { $0.latitude != nil && $0.longitude != nil }
        case "已采集":
            return store.buildings.filter { $0.verification == .verified || $0.verification == .userCorrected }
        default:
            return store.buildings
        }
    }

    private var mapBuildings: [MapBuildingLabel] {
        visibleBuildings.compactMap { building in
            let coordinate: CLLocationCoordinate2D?
            if let ring = building.boundary, ring.count >= 3 {
                coordinate = Self.interiorCenter(of: ring) ?? building.latitude.flatMap { latitude in
                    building.longitude.map { longitude in CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
                }
            } else if let latitude = building.latitude, let longitude = building.longitude {
                coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
            } else {
                coordinate = nil
            }
            guard let coordinate else { return nil }
            return MapBuildingLabel(
                id: building.id.uuidString,
                number: building.buildingNumber,
                coordinate: coordinate,
                isEntrance: false,
                entranceKind: nil,
                isEditable: true
            )
        } + store.entrances.compactMap { entrance in
            guard store.buildings.contains(where: { $0.id == entrance.buildingID }) else { return nil }
            return MapBuildingLabel(
                id: entrance.id.uuidString,
                number: entranceMapTitle(entrance.kind),
                coordinate: entrance.coordinate,
                isEntrance: true,
                entranceKind: entrance.kind,
                isEditable: false
            )
        }
    }

    private var mapPolygons: [MapPolygonLabel] {
        let communities = store.communities.compactMap { item -> MapPolygonLabel? in
            guard let ring = item.boundary, ring.count >= 3 else { return nil }
            return MapPolygonLabel(id: "community-\(item.id.uuidString)", coordinates: ring, kind: .community)
        }
        let visibleIDs = Set(visibleBuildings.map(\.id))
        let buildings = store.buildings.filter { visibleIDs.contains($0.id) }.compactMap { item -> MapPolygonLabel? in
            guard let ring = item.boundary, ring.count >= 3 else { return nil }
            return MapPolygonLabel(id: "building-\(item.id.uuidString)", coordinates: ring, kind: .building)
        }
        return communities + buildings
    }

    private static func interiorCenter(of ring: [[Double]]) -> CLLocationCoordinate2D? {
        let points = ring.compactMap { pair -> (Double, Double)? in
            guard pair.count >= 2, pair[0].isFinite, pair[1].isFinite else { return nil }
            return (pair[0], pair[1])
        }
        guard points.count >= 3 else { return nil }
        let polygon = Array(points.dropLast(points.first?.0 == points.last?.0 && points.first?.1 == points.last?.1 ? 1 : 0))
        guard polygon.count >= 3 else { return nil }

        func contains(_ x: Double, _ y: Double) -> Bool {
            var inside = false
            var j = polygon.count - 1
            for i in polygon.indices {
                let a = polygon[i], b = polygon[j]
                if ((a.1 > y) != (b.1 > y)) &&
                    x < (b.0 - a.0) * (y - a.1) / ((b.1 - a.1) == 0 ? 0.000000001 : (b.1 - a.1)) + a.0 {
                    inside.toggle()
                }
                j = i
            }
            return inside
        }

        let minX = polygon.map { $0.0 }.min()!, maxX = polygon.map { $0.0 }.max()!
        let minY = polygon.map { $0.1 }.min()!, maxY = polygon.map { $0.1 }.max()!
        let meanY = (minY + maxY) / 2
        let scaleX = max(cos(meanY * .pi / 180), 0.01)

        func edgeDistance(_ x: Double, _ y: Double) -> Double {
            var best = Double.greatestFiniteMagnitude
            for i in polygon.indices {
                let a = polygon[i], b = polygon[(i + 1) % polygon.count]
                let ax = a.0 * scaleX, bx = b.0 * scaleX, px = x * scaleX
                let dx = bx - ax, dy = b.1 - a.1
                let length = dx * dx + dy * dy
                let t = length == 0 ? 0 : max(0, min(1, ((px - ax) * dx + (y - a.1) * dy) / length))
                let ex = px - (ax + t * dx), ey = y - (a.1 + t * dy)
                best = min(best, ex * ex + ey * ey)
            }
            return best
        }

        var bestPoint: (Double, Double)?
        var bestDistance = -1.0
        let columns = 28, rows = 28
        for row in 0...rows {
            for column in 0...columns {
                let x = minX + (maxX - minX) * Double(column) / Double(columns)
                let y = minY + (maxY - minY) * Double(row) / Double(rows)
                if contains(x, y) {
                    let distance = edgeDistance(x, y)
                    if distance > bestDistance {
                        bestDistance = distance
                        bestPoint = (x, y)
                    }
                }
            }
        }
        guard let bestPoint else { return nil }
        return CLLocationCoordinate2D(latitude: bestPoint.1, longitude: bestPoint.0)
    }

    private var pendingBuildings: [DeliveryBuilding] {
        store.buildings.filter { $0.latitude == nil || $0.longitude == nil }
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                QijiMapView(
                    center: area.center,
                    buildings: mapBuildings,
                    polygons: mapPolygons,
                    is3D: $is3D,
                    resetCameraID: $cameraResetID,
                    routeLegs: routeLegs,
                    onBuildingTap: { rawID in
                        guard let id = UUID(uuidString: rawID),
                              let building = store.buildings.first(where: { $0.id == id }) else { return }
                        selectedBuildingID = id
                        editBuildingNumber = building.buildingNumber.filter(\.isNumber)
                    }
                )
                .ignoresSafeArea()

                VStack(spacing: 0) {
                    HStack(alignment: .top) {
                        header
                        Spacer()
                    }
                    .padding(.horizontal, 17)
                    .padding(.top, 12)

                    Spacer()

                    HStack {
                        Spacer()
                        VStack(spacing: 10) {
                            mapActionButton(symbol: "location.fill", fill: QijiDesign.blue, foreground: .white) {
                                locationService.locateNow()
                                cameraResetID += 1
                            }
                            mapActionButton(symbol: is3D ? "view.2d" : "view.3d", fill: .white) {
                                withAnimation(QijiDesign.spring(0.38, 0.82)) { is3D.toggle() }
                            }
                            .overlay(alignment: .bottom) {
                                Text(is3D ? "3D" : "2D")
                                    .font(.system(size: 8, weight: .bold))
                                    .foregroundStyle(QijiDesign.secondaryInk)
                                    .offset(y: 9)
                            }
                        }
                        .padding(.trailing, 14)
                    }
                    .padding(.bottom, min(drawerExpanded ? 475 : 215, geometry.size.height * 0.62))
                }

                VStack {
                    Spacer(minLength: 0)
                    mapDrawer
                        .frame(maxWidth: .infinity)
                        .frame(height: drawerExpanded ? min(geometry.size.height * 0.68, 560) : 218, alignment: .top)
                        .background(.regularMaterial, in: UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26))
                        .overlay(alignment: .top) {
                            UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26)
                                .stroke(.white.opacity(0.82), lineWidth: 1)
                                .allowsHitTesting(false)
                        }
                        .shadow(color: QijiDesign.ink.opacity(0.16), radius: 22, x: 0, y: -5)
                }
                .ignoresSafeArea(edges: .bottom)
            }
        }
        .onChange(of: isPlaceSearchFocused) { focused in
            if focused {
                withAnimation(QijiDesign.spring(0.38, 0.84)) { drawerExpanded = true }
            }
        }
        .onChange(of: locationService.latitude) { latitude in
            guard let latitude, let longitude = locationService.longitude else { return }
            let current = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
            area.setCenter(current)
            if let destination = selectedPlaceCoordinate, routeLegs.isEmpty {
                Task { await planRoute(from: current, to: destination, title: selectedPlaceTitle) }
            }
        }
        .onChange(of: locationService.authorizationDenied) { denied in
            showLocationDenied = denied
        }
        .alert("无法获取定位", isPresented: $showLocationDenied) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("请在 iPhone 设置中允许骑迹使用位置。")
        }
        .alert("编辑楼栋号", isPresented: Binding(
            get: { selectedBuildingID != nil },
            set: { if !$0 { selectedBuildingID = nil; editBuildingNumber = "" } }
        )) {
            TextField("只输入数字，例如 3", text: $editBuildingNumber)
                .keyboardType(.numberPad)
            Button("取消", role: .cancel) {
                selectedBuildingID = nil
                editBuildingNumber = ""
            }
            Button("保存") {
                if let id = selectedBuildingID {
                    let digits = editBuildingNumber.filter(\.isNumber)
                    store.updateBuildingNumber(buildingID: id, number: digits.isEmpty ? "" : "\(digits)栋")
                }
                selectedBuildingID = nil
                editBuildingNumber = ""
            }
        } message: {
            Text("楼栋号会自动添加“栋”，并显示在楼栋轮廓中心。")
        }
        .sheet(isPresented: $showOfflineMap) {
            let fallback = CLLocationCoordinate2D(latitude: 28.68, longitude: 115.88)
            let current = locationService.latitude.flatMap { latitude in
                locationService.longitude.map { longitude in CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
            } ?? area.center ?? fallback
            OfflineMapSheet(service: offlineMapService, center: current)
        }
    }

    private var mapDrawer: some View {
        VStack(spacing: 0) {
            placeSearchBar

            Capsule()
                .fill(QijiDesign.secondaryInk.opacity(0.38))
                .frame(width: 38, height: 5)
                .frame(maxWidth: .infinity)
                .frame(height: 28)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 6)
                        .onEnded { value in
                            if value.translation.height < -24 {
                                withAnimation(QijiDesign.spring(0.38, 0.84)) { drawerExpanded = true }
                            } else if value.translation.height > 24 {
                                withAnimation(QijiDesign.spring(0.38, 0.84)) { drawerExpanded = false }
                            }
                        }
                )

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("地图工具")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(QijiDesign.ink)
                    Text("楼栋筛选 · 数据管理")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(QijiDesign.secondaryInk)
                }
                Spacer()
                Button {
                    withAnimation(QijiDesign.spring(0.38, 0.82)) { drawerExpanded.toggle() }
                } label: {
                    Image(systemName: drawerExpanded ? "chevron.down" : "chevron.up")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(QijiDesign.ink)
                        .frame(width: 36, height: 36)
                        .background(.white.opacity(0.86), in: Circle())
                }
                .buttonStyle(QijiPressStyle())
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 12)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    if isSearchingPlaces {
                        HStack(spacing: 8) {
                            ProgressView().tint(QijiDesign.blue)
                            Text("正在搜索地点…").font(.system(size: 11, weight: .medium)).foregroundStyle(QijiDesign.secondaryInk)
                        }
                    }
                    if !routeMessage.isEmpty {
                        Text(routeMessage)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(QijiDesign.secondaryInk)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if !placeResults.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(placeResults) { place in
                                Button { choosePlace(place) } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: "mappin.and.ellipse")
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundStyle(QijiDesign.blue)
                                            .frame(width: 32, height: 32)
                                            .background(QijiDesign.blue.opacity(0.09), in: Circle())
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(place.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(QijiDesign.ink).lineLimit(1)
                                            Text(place.address.isEmpty ? "地图搜索结果" : place.address).font(.system(size: 10)).foregroundStyle(QijiDesign.secondaryInk).lineLimit(1)
                                        }
                                        Spacer()
                                        Image(systemName: "arrow.up.left").font(.system(size: 10, weight: .bold)).foregroundStyle(QijiDesign.secondaryInk)
                                    }
                                    .padding(.vertical, 9)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                if place.id != placeResults.last?.id { Divider().overlay(QijiDesign.secondaryInk.opacity(0.10)) }
                            }
                        }
                        .padding(.horizontal, 12)
                        .background(.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    }
                    if !routeLegs.isEmpty {
                        routeOverview
                    }
                    HStack(spacing: 8) {
                        ForEach(filters, id: \.self) { filter in
                            Button {
                                withAnimation(QijiDesign.spring(0.32, 0.82)) { selectedFilter = filter }
                            } label: {
                                HStack(spacing: 5) {
                                    if selectedFilter == filter {
                                        Circle().fill(QijiDesign.sky).frame(width: 6, height: 6)
                                    }
                                    Text(filter)
                                        .font(.system(size: 11, weight: .semibold))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.85)
                                }
                                .foregroundStyle(selectedFilter == filter ? .white : QijiDesign.ink)
                                .frame(maxWidth: .infinity)
                                .frame(height: 38)
                                .background(selectedFilter == filter ? QijiDesign.ink : .white.opacity(0.92), in: Capsule())
                            }
                            .buttonStyle(QijiPressStyle(pressedScale: 0.97))
                        }
                    }

                    if drawerExpanded {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            drawerTool(title: "离线地图", subtitle: "下载与管理", symbol: "map") { showOfflineMap = true }
                            drawerTool(title: "刷新楼栋", subtitle: "更新本地数据", symbol: "arrow.clockwise") { store.refresh() }
                            drawerTool(title: "地图视角", subtitle: is3D ? "切换为 2D" : "切换为 3D", symbol: "view.3d") {
                                withAnimation(QijiDesign.spring(0.38, 0.82)) { is3D.toggle() }
                            }
                        }
                        mapSummary
                    } else {
                        HStack(spacing: 0) {
                            drawerMetric(value: "\(store.communities.count)", title: "小区")
                                .frame(maxWidth: .infinity, alignment: .leading)
                            drawerMetric(value: "\(store.buildings.count)", title: "楼栋")
                                .frame(maxWidth: .infinity, alignment: .center)
                            drawerMetric(value: "\(store.entrances.count)", title: "入口")
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                        .padding(.vertical, 5)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 2)
                .padding(.bottom, 26)
            }
            .scrollDisabled(!drawerExpanded)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private var placeSearchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(QijiDesign.blue)
            TextField("搜索地点、小区、道路或楼栋", text: $searchText)
                .font(.system(size: 13, weight: .medium))
                .focused($isPlaceSearchFocused)
                .foregroundStyle(QijiDesign.ink)
                .submitLabel(.search)
                .onSubmit { Task { await performPlaceSearch() } }
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                    placeResults = []
                    routeMessage = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(QijiDesign.secondaryInk)
                }
                .buttonStyle(.plain)
            }
            Button {
                Task { await performPlaceSearch() }
            } label: {
                Image(systemName: "arrow.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(QijiDesign.blue, in: Circle())
            }
            .buttonStyle(QijiPressStyle(pressedScale: 0.94))
            .disabled(searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSearchingPlaces)
        }
        .padding(.leading, 14)
        .padding(.trailing, 7)
        .frame(height: 46)
        .background(.white.opacity(0.96), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(QijiDesign.secondaryInk.opacity(0.10), lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.top, 9)
        .padding(.bottom, 3)
    }

    private var routeOverview: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("混合路线").font(.system(size: 13, weight: .bold)).foregroundStyle(QijiDesign.ink)
                Spacer()
                Text(selectedPlaceTitle).font(.system(size: 10, weight: .medium)).foregroundStyle(QijiDesign.secondaryInk).lineLimit(1)
            }
            HStack(spacing: 14) {
                let cycling = routeLegs.filter { $0.mode == .cycling }
                let walking = routeLegs.filter { $0.mode == .walking }
                Label("\(cycling.count) 段骑行", systemImage: "bicycle")
                    .foregroundStyle(QijiDesign.blue)
                Label("\(walking.count) 段步行", systemImage: "figure.walk")
                    .foregroundStyle(Color.green)
                Spacer()
                Text(String(format: "%.1f km", routeLegs.reduce(0) { $0 + $1.distanceMeters } / 1000))
                    .foregroundStyle(QijiDesign.ink)
            }
            .font(.system(size: 10, weight: .semibold))
            ForEach(Array(routeLegs.enumerated()), id: \.offset) { item in
                let leg = item.element
                VStack(alignment: .leading, spacing: 5) {
                    Label("\(leg.fromTitle) → \(leg.toTitle)", systemImage: leg.mode.symbol)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(leg.mode == .cycling ? QijiDesign.blue : Color.green)
                    Text(String(format: "%.0f 米 · 约 %.0f 分钟", leg.distanceMeters, leg.durationSeconds / 60))
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(QijiDesign.secondaryInk)
                    ForEach(Array(leg.instructions.prefix(3).enumerated()), id: \.offset) { step in
                        Text(step.element)
                            .font(.system(size: 10))
                            .foregroundStyle(QijiDesign.ink.opacity(0.82))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 5)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.84), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
    }

    @MainActor
    private func performPlaceSearch() async {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        isSearchingPlaces = true
        routeMessage = ""
        do {
            let center = locationService.latitude.flatMap { latitude in
                locationService.longitude.map { CLLocationCoordinate2D(latitude: latitude, longitude: $0) }
            } ?? area.center
            placeResults = try await placeSearchService.search(query, near: center)
            if placeResults.isEmpty { routeMessage = "没有找到地点，试试更完整的名称。" }
        } catch {
            routeMessage = "地点搜索失败，请检查网络后重试。"
            placeResults = []
        }
        isSearchingPlaces = false
    }

    @MainActor
    private func choosePlace(_ place: MapPlaceResult) {
        selectedPlaceTitle = place.name
        selectedPlaceCoordinate = place.coordinate
        searchText = place.name
        placeResults = []
        area.setCenter(place.coordinate)
        cameraResetID += 1
        routeLegs = []
        guard let latitude = locationService.latitude,
              let longitude = locationService.longitude else {
            routeMessage = "已定位目的地，正在获取当前位置…"
            locationService.locateNow()
            return
        }
        let start = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        Task { await planRoute(from: start, to: place.coordinate, title: place.name) }
    }

    @MainActor
    private func planRoute(
        from start: CLLocationCoordinate2D,
        to destination: CLLocationCoordinate2D,
        title: String
    ) async {
        routeMessage = "正在计算最近可行路线…"
        do {
            let legs = try await mixedRoutingService.buildToDestination(
                from: start,
                destination: destination,
                destinationTitle: title,
                entrances: store.entrances
            )
            routeLegs = legs
            routeMessage = legs.isEmpty ? "没有找到可行路线，请换一个目的地试试。" : "已按附近已采集入口衔接骑行与步行路段。"
        } catch {
            routeMessage = error.localizedDescription
            routeLegs = []
        }
    }

    private func drawerTool(title: String, subtitle: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(QijiDesign.blue)
                    .frame(width: 34, height: 34)
                    .background(QijiDesign.blue.opacity(0.09), in: RoundedRectangle(cornerRadius: 11))
                Text(title).font(.system(size: 12, weight: .bold)).foregroundStyle(QijiDesign.ink)
                Text(subtitle).font(.system(size: 9, weight: .medium)).foregroundStyle(QijiDesign.secondaryInk)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 102, alignment: .topLeading)
            .padding(11)
            .background(.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(QijiPressStyle())
    }

    private func drawerMetric(value: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value).font(.system(size: 19, weight: .bold, design: .rounded)).foregroundStyle(QijiDesign.ink)
            Text(title).font(.system(size: 10, weight: .medium)).foregroundStyle(QijiDesign.secondaryInk)
        }
    }

    private func mapActionButton(symbol: String, fill: Color, foreground: Color = QijiDesign.ink, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(foreground)
                .frame(width: 43, height: 43)
                .background(fill, in: Circle())
                .shadow(color: QijiDesign.ink.opacity(0.10), radius: 12, x: 0, y: 4)
        }
        .buttonStyle(QijiPressStyle(pressedScale: 0.95))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Q I J I  /  DELIVERY")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(QijiDesign.blue)
            Text("配送地图")
                .font(.system(size: 25, weight: .bold, design: .rounded))
                .foregroundStyle(QijiDesign.ink)
            HStack(spacing: 5) {
                Circle().fill(QijiDesign.blue).frame(width: 5, height: 5)
                Text("南昌 · 西湖区")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(QijiDesign.secondaryInk)
            }
        }
        .padding(.vertical, 8)
    }

    private var mapSummary: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("配送区域概览")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(QijiDesign.ink)
                    Text("楼栋数据与入口信息")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(QijiDesign.secondaryInk)
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 18) {
                drawerMetric(value: "\(store.communities.count)", title: "小区")
                drawerMetric(value: "\(visibleBuildings.count)", title: "当前楼栋")
                drawerMetric(value: "\(store.entrances.count)", title: "入口")
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.78), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func summaryItem(value: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value).font(.system(size: 19, weight: .bold, design: .rounded)).foregroundStyle(Color(red: 0.16, green: 0.18, blue: 0.21))
            Text(title).font(.system(size: 10, weight: .medium)).foregroundStyle(QijiDesign.secondaryInk)
        }
        .frame(minWidth: 68, alignment: .leading)
    }

    private func entranceMapTitle(_ kind: BuildingEntrance.Kind) -> String {
        switch kind {
        case .pedestrian: return "步行口"
        case .vehicle: return "车行口"
        case .undergroundGarage: return "地库"
        case .parking: return "停车"
        }
    }
}

struct QijiMapView: UIViewRepresentable {
    let center: CLLocationCoordinate2D?
    let buildings: [MapBuildingLabel]
    let polygons: [MapPolygonLabel]
    @Binding var is3D: Bool
    @Binding var resetCameraID: Int
    let routeLegs: [MixedModeRouteLeg]
    let onBuildingTap: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MapView {
        let initialCenter = center ?? CLLocationCoordinate2D(latitude: 28.68, longitude: 115.88)
        let camera = CameraOptions(center: initialCenter, zoom: center == nil ? 13 : 16)
        let mapView = MapView(frame: .zero, mapInitOptions: MapInitOptions(cameraOptions: camera))
        context.coordinator.attach(to: mapView)
        context.coordinator.update(buildings: buildings, onBuildingTap: onBuildingTap)
        context.coordinator.update(polygons: polygons)
        context.coordinator.updateRoute(routeLegs, on: mapView)
        return mapView
    }

    func updateUIView(_ mapView: MapView, context: Context) {
        context.coordinator.updateCameraIfNeeded(center, on: mapView)
        context.coordinator.updateCameraMode(is3D: is3D, on: mapView)
        context.coordinator.resetCameraIfNeeded(resetCameraID, center: center, is3D: is3D, on: mapView)
        context.coordinator.update(buildings: buildings, onBuildingTap: onBuildingTap)
        context.coordinator.update(polygons: polygons)
        context.coordinator.updateRoute(routeLegs, on: mapView)
    }

    final class Coordinator {
        private var annotationManager: PointAnnotationManager?
        private var polygonManager: PolygonAnnotationManager?
        private var routeLineManager: PolylineAnnotationManager?
        private var lastRouteSignature = ""
        private var lastCameraCenter: CLLocationCoordinate2D?
        private var lastCameraMode3D = false
        private var lastResetCameraID = 0

        func updateCameraIfNeeded(_ center: CLLocationCoordinate2D?, on mapView: MapView) {
            guard let center else { return }
            if let previous = lastCameraCenter,
               abs(previous.latitude - center.latitude) < 0.000001,
               abs(previous.longitude - center.longitude) < 0.000001 {
                return
            }
            lastCameraCenter = center
            mapView.mapboxMap.setCamera(to: CameraOptions(center: center, zoom: 16, pitch: lastCameraMode3D ? 55 : 0))
        }

        func updateCameraMode(is3D: Bool, on mapView: MapView) {
            guard lastCameraMode3D != is3D else { return }
            lastCameraMode3D = is3D
            let camera = mapView.mapboxMap.cameraState
            mapView.mapboxMap.setCamera(to: CameraOptions(
                center: camera.center,
                zoom: camera.zoom,
                bearing: camera.bearing,
                pitch: is3D ? 55 : 0
            ))
        }

        func resetCameraIfNeeded(_ resetID: Int, center: CLLocationCoordinate2D?, is3D: Bool, on mapView: MapView) {
            guard resetID != lastResetCameraID else { return }
            lastResetCameraID = resetID
            let target = center ?? mapView.mapboxMap.cameraState.center
            lastCameraCenter = target
            lastCameraMode3D = is3D
            mapView.mapboxMap.setCamera(to: CameraOptions(
                center: target,
                zoom: center == nil ? 13 : 16,
                bearing: 0,
                pitch: is3D ? 55 : 0
            ))
        }

        func attach(to mapView: MapView) {
            mapView.location.options.puckType = .puck2D(.makeDefault(showBearing: true))
            mapView.location.options.puckBearing = .heading
            mapView.location.options.puckBearingEnabled = true
            polygonManager = mapView.annotations.makePolygonAnnotationManager()
            routeLineManager = mapView.annotations.makePolylineAnnotationManager()
            annotationManager = mapView.annotations.makePointAnnotationManager()
            annotationManager?.iconAllowOverlap = true
            annotationManager?.textAllowOverlap = true
        }

        func updateRoute(_ legs: [MixedModeRouteLeg], on mapView: MapView) {
            guard let routeLineManager else { return }
            let signature = legs.map { leg in
                "\(leg.mode.rawValue):\(leg.coordinates.count):\(leg.coordinates.first?.latitude ?? 0):\(leg.coordinates.last?.longitude ?? 0)"
            }.joined(separator: "|")
            guard signature != lastRouteSignature else { return }
            lastRouteSignature = signature
            routeLineManager.annotations = legs.compactMap { leg in
                guard leg.coordinates.count >= 2 else { return nil }
                var line = PolylineAnnotation(lineCoordinates: leg.coordinates)
                line.lineColor = StyleColor(leg.mode == .cycling ? UIColor.systemBlue : UIColor.systemGreen)
                line.lineWidth = 6
                line.lineOpacity = 0.92
                return line
            }
            let coordinates = legs.flatMap { $0.coordinates }
            guard coordinates.count >= 2,
                  let camera = try? mapView.mapboxMap.camera(
                    for: coordinates,
                    camera: CameraOptions(zoom: 14),
                    coordinatesPadding: UIEdgeInsets(top: 110, left: 45, bottom: 300, right: 45),
                    maxZoom: 16,
                    offset: nil
                  ) else { return }
            mapView.mapboxMap.setCamera(to: camera)
        }

        func update(polygons: [MapPolygonLabel]) {
            guard let polygonManager else { return }
            polygonManager.annotations = polygons.compactMap { item in
                let coordinates = item.coordinates.compactMap { pair -> CLLocationCoordinate2D? in
                    guard pair.count >= 2, pair[0].isFinite, pair[1].isFinite,
                          (-180...180).contains(pair[0]), (-90...90).contains(pair[1]) else { return nil }
                    return CLLocationCoordinate2D(latitude: pair[1], longitude: pair[0])
                }
                guard coordinates.count >= 3 else { return nil }
                var ring = coordinates
                if let first = ring.first, let last = ring.last,
                   first.latitude != last.latitude || first.longitude != last.longitude { ring.append(first) }
                let color: UIColor = item.kind == .community
                    ? UIColor(red: 0.12, green: 0.48, blue: 0.88, alpha: 1)
                    : UIColor(red: 0.95, green: 0.34, blue: 0.16, alpha: 1)
                var annotation = PolygonAnnotation(polygon: Polygon(outerRing: Ring(coordinates: ring)))
                annotation.fillColor = StyleColor(color)
                annotation.fillOpacity = item.kind == .community ? 0.10 : 0.28
                annotation.fillOutlineColor = StyleColor(color)
                return annotation
            }
        }
        func update(buildings: [MapBuildingLabel], onBuildingTap: @escaping (String) -> Void) {
            guard let annotationManager else { return }
            annotationManager.annotations = buildings.map { item in
                var annotation = PointAnnotation(coordinate: item.coordinate)
                if item.isEditable {
                    annotation.textField = item.number.isEmpty ? "●" : "●\n\(item.number)"
                } else {
                    annotation.textField = item.number
                }
                annotation.textColor = StyleColor(UIColor.white)
                let halo: UIColor
                if item.isEntrance {
                    switch item.entranceKind {
                    case .pedestrian: halo = .systemGreen
                    case .vehicle: halo = .systemBlue
                    case .undergroundGarage: halo = .systemPurple
                    case .parking: halo = .systemOrange
                    case .none: halo = .darkGray
                    }
                } else {
                    halo = UIColor(red: 0.86, green: 0.12, blue: 0.16, alpha: 1)
                }
                annotation.textHaloColor = StyleColor(halo)
                annotation.textHaloWidth = item.isEntrance ? 3 : 4
                annotation.textSize = item.isEntrance ? 10 : (item.isEditable ? 15 : 13)
                if item.isEditable {
                    annotation.tapHandler = { _ in
                        onBuildingTap(item.id)
                        return true
                    }
                }
                return annotation
            }
        }
    }
}

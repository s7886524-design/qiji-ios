import SwiftUI
import CoreLocation
import MapboxMaps
import UIKit

struct MapBuildingLabel: Identifiable {
    let id: String
    let number: String
    let coordinate: CLLocationCoordinate2D
    let isEntrance: Bool
    let entranceKind: BuildingEntrance.Kind?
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
    @State private var selectedFilter = "全部楼栋"

    private let filters = ["全部楼栋", "已定位", "待采集"]

    private var mapBuildings: [MapBuildingLabel] {
        guard selectedFilter != "待采集" else { return [] }
        return store.buildings.compactMap { building in
            guard let latitude = building.latitude,
                  let longitude = building.longitude else { return nil }
            return MapBuildingLabel(
                id: building.id.uuidString,
                number: building.buildingNumber,
                coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
                isEntrance: false,
                entranceKind: nil
            )
        } + store.entrances.compactMap { entrance in
            guard store.buildings.contains(where: { $0.id == entrance.buildingID }) else { return nil }
            return MapBuildingLabel(
                id: entrance.id.uuidString,
                number: entranceMapTitle(entrance.kind),
                coordinate: entrance.coordinate,
                isEntrance: true,
                entranceKind: entrance.kind
            )
        }
    }

    private var mapPolygons: [MapPolygonLabel] {
        guard selectedFilter != "待采集" else { return [] }
        let communities = store.communities.compactMap { item -> MapPolygonLabel? in
            guard let ring = item.boundary, ring.count >= 3 else { return nil }
            return MapPolygonLabel(id: "community-\(item.id.uuidString)", coordinates: ring, kind: .community)
        }
        let buildings = store.buildings.compactMap { item -> MapPolygonLabel? in
            guard let ring = item.boundary, ring.count >= 3 else { return nil }
            return MapPolygonLabel(id: "building-\(item.id.uuidString)", coordinates: ring, kind: .building)
        }
        return communities + buildings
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
                    resetCameraID: $cameraResetID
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
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 8)
                                .onEnded { value in
                                    let shouldExpand = value.translation.height < -35
                                    let shouldCollapse = value.translation.height > 35
                                    withAnimation(QijiDesign.spring(0.38, 0.84)) {
                                        if shouldExpand { drawerExpanded = true }
                                        if shouldCollapse { drawerExpanded = false }
                                    }
                                }
                        )
                }
                .ignoresSafeArea(edges: .bottom)
            }
        }
        .onChange(of: locationService.latitude) { latitude in
            guard let latitude, let longitude = locationService.longitude else { return }
            area.setCenter(CLLocationCoordinate2D(latitude: latitude, longitude: longitude))
        }
        .onChange(of: locationService.authorizationDenied) { denied in
            showLocationDenied = denied
        }
        .alert("无法获取定位", isPresented: $showLocationDenied) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("请在 iPhone 设置中允许骑迹使用位置。")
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
        VStack(alignment: .leading, spacing: 14) {
            Capsule()
                .fill(QijiDesign.secondaryInk.opacity(0.35))
                .frame(width: 36, height: 5)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)

            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("地图工具")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(QijiDesign.ink)
                    Text("楼栋筛选 · 数据管理 · 地图设置")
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
                        .frame(width: 34, height: 34)
                        .background(.white.opacity(0.8), in: Circle())
                }
                .buttonStyle(QijiPressStyle())
            }
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(QijiDesign.spring(0.38, 0.82)) { drawerExpanded = true }
            }

            HStack(spacing: 7) {
                ForEach(filters, id: \.self) { filter in
                    Button {
                        withAnimation(QijiDesign.spring(0.32, 0.82)) { selectedFilter = filter }
                    } label: {
                        HStack(spacing: 6) {
                            if selectedFilter == filter { Circle().fill(QijiDesign.sky).frame(width: 6, height: 6) }
                            Text(filter).font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(selectedFilter == filter ? .white : QijiDesign.ink)
                        .padding(.horizontal, 13).padding(.vertical, 10)
                        .background(selectedFilter == filter ? QijiDesign.ink : .white.opacity(0.9), in: Capsule())
                    }
                    .buttonStyle(QijiPressStyle(pressedScale: 0.96))
                }
            }

            if drawerExpanded {
                HStack(spacing: 10) {
                    drawerTool(title: "离线地图", subtitle: "下载与管理", symbol: "map") { showOfflineMap = true }
                    drawerTool(title: "刷新楼栋", subtitle: "同步本地数据", symbol: "arrow.clockwise") { store.refresh() }
                    drawerTool(title: "地图设置", subtitle: "视角与显示", symbol: "slider.horizontal.3") {
                        withAnimation(QijiDesign.spring(0.38, 0.82)) { is3D.toggle() }
                    }
                }
                mapSummary
                    .padding(.horizontal, -3)
            } else {
                HStack(spacing: 0) {
                    drawerMetric(value: "\(store.communities.count)", title: "小区")
                    Spacer()
                    drawerMetric(value: "\(store.buildings.count)", title: "楼栋")
                    Spacer()
                    drawerMetric(value: "\(store.entrances.count)", title: "入口")
                    Spacer()
                    Text("上滑展开工具")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(QijiDesign.secondaryInk)
                }
                .padding(.vertical, 7)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 17)
        .padding(.bottom, 28)
        .frame(maxHeight: .infinity, alignment: .top)
        .clipped()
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
            .padding(11)
            .background(.white.opacity(0.76), in: RoundedRectangle(cornerRadius: 16))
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
                    Text(selectedFilter == "待采集" ? "需要补充的位置" : "配送区域概览")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(QijiDesign.ink)
                    Text(selectedFilter == "待采集" ? "完成楼栋定位后可参与路线规划" : "楼栋数据与入口信息")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(QijiDesign.secondaryInk)
                }
            }
            if selectedFilter == "待采集" {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(pendingBuildings.count)")
                        .font(.system(size: 31, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(QijiDesign.ink)
                    Text("栋待采集")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(QijiDesign.secondaryInk)
                    Spacer()
                    if pendingBuildings.isEmpty {
                        Text("全部完成").font(.system(size: 11, weight: .semibold)).foregroundStyle(.green)
                    }
                }
                if !pendingBuildings.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 7) {
                            ForEach(pendingBuildings.prefix(8)) { building in
                                Text("\(store.communityName(for: building)) · \(building.buildingNumber)")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(QijiDesign.ink)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(QijiDesign.canvas, in: Capsule())
                            }
                        }
                    }
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    summaryItem(value: "\(store.communities.count)", title: "小区")
                    Spacer()
                    summaryItem(value: "\(store.buildings.count)", title: "登记楼栋")
                    Spacer()
                    summaryItem(value: "\(store.buildings.filter { $0.latitude != nil && $0.longitude != nil }.count)", title: "已采集")
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("\(store.entrances.count)")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(QijiDesign.ink)
                        Text("入口点")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(QijiDesign.secondaryInk)
                    }
                }
            }
        }
        .padding(.horizontal, 17)
        .padding(.vertical, 15)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous).stroke(.white.opacity(0.8), lineWidth: 1))
        .shadow(color: QijiDesign.ink.opacity(0.13), radius: 22, x: 0, y: 7)
        .padding(.horizontal, 11)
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

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MapView {
        let initialCenter = center ?? CLLocationCoordinate2D(latitude: 28.68, longitude: 115.88)
        let camera = CameraOptions(center: initialCenter, zoom: center == nil ? 13 : 16)
        let mapView = MapView(frame: .zero, mapInitOptions: MapInitOptions(cameraOptions: camera))
        context.coordinator.attach(to: mapView)
        context.coordinator.update(buildings: buildings)
        context.coordinator.update(polygons: polygons)
        return mapView
    }

    func updateUIView(_ mapView: MapView, context: Context) {
        context.coordinator.updateCameraIfNeeded(center, on: mapView)
        context.coordinator.updateCameraMode(is3D: is3D, on: mapView)
        context.coordinator.resetCameraIfNeeded(resetCameraID, center: center, is3D: is3D, on: mapView)
        context.coordinator.update(buildings: buildings)
        context.coordinator.update(polygons: polygons)
    }

    final class Coordinator {
        private var annotationManager: PointAnnotationManager?
        private var polygonManager: PolygonAnnotationManager?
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
            mapView.location.options.puckType = .puck2D()
            polygonManager = mapView.annotations.makePolygonAnnotationManager()
            annotationManager = mapView.annotations.makePointAnnotationManager()
            annotationManager?.iconAllowOverlap = true
            annotationManager?.textAllowOverlap = true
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
        func update(buildings: [MapBuildingLabel]) {
            guard let annotationManager else { return }
            annotationManager.annotations = buildings.map { item in
                var annotation = PointAnnotation(coordinate: item.coordinate)
                annotation.textField = item.number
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
                annotation.textSize = item.isEntrance ? 10 : 13
                return annotation
            }
        }
    }
}

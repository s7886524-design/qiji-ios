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
    @State private var showMapOptions = false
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
        ZStack(alignment: .top) {
            QijiMapView(center: area.center, buildings: mapBuildings, polygons: mapPolygons)
                .ignoresSafeArea()

            VStack(spacing: 10) {
                header
                HStack(spacing: 8) {
                    ForEach(filters, id: \.self) { filter in
                        Button { selectedFilter = filter } label: {
                            Text(filter)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(selectedFilter == filter ? .white : Color(red: 0.25, green: 0.28, blue: 0.32))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(selectedFilter == filter ? Color(red: 0.86, green: 0.12, blue: 0.16) : .white, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                Spacer()
                mapSummary
            }
            .padding(.top, 8)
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
        .confirmationDialog("地图工具", isPresented: $showMapOptions, titleVisibility: .visible) {
            Button("定位到当前位置") { locationService.locateNow() }
            Button("离线地图管理") { showOfflineMap = true }
            Button("刷新楼栋数据") { store.refresh() }
            Button("取消", role: .cancel) {}
        }
        .sheet(isPresented: $showOfflineMap) {
            let fallback = CLLocationCoordinate2D(latitude: 28.68, longitude: 115.88)
            let current = locationService.latitude.flatMap { latitude in
                locationService.longitude.map { longitude in CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
            } ?? area.center ?? fallback
            OfflineMapSheet(service: offlineMapService, center: current)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("骑迹配送地图")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Color(red: 0.12, green: 0.14, blue: 0.17))
                Text("南昌 · 西湖区")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color(red: 0.48, green: 0.51, blue: 0.55))
            }
            Spacer()
            Button { showMapOptions = true } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color(red: 0.22, green: 0.25, blue: 0.29))
                    .frame(width: 40, height: 40)
                    .background(Color.white, in: Circle())
            }
            Button { locationService.locateNow() } label: {
                Image(systemName: "location.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Color(red: 0.86, green: 0.12, blue: 0.16), in: Circle())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(.white, in: RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
        .padding(.horizontal, 14)
    }

    private var mapSummary: some View {
        VStack(alignment: .leading, spacing: 10) {
            if selectedFilter == "待采集" {
                HStack {
                    Text("待采集楼栋")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color(red: 0.16, green: 0.18, blue: 0.21))
                    Spacer()
                    Text("\(pendingBuildings.count) 栋")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(red: 0.86, green: 0.12, blue: 0.16))
                }
                if pendingBuildings.isEmpty {
                    Text("当前没有待采集楼栋")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(pendingBuildings.prefix(4)) { building in
                        HStack(spacing: 6) {
                            Circle().fill(Color(red: 0.86, green: 0.12, blue: 0.16)).frame(width: 6, height: 6)
                            Text("\(store.communityName(for: building)) · \(building.buildingNumber)")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color(red: 0.25, green: 0.28, blue: 0.32))
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                    }
                    if pendingBuildings.count > 4 {
                        Text("还有 \(pendingBuildings.count - 4) 栋待采集，请在「楼栋」页面继续登记位置")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                HStack(spacing: 0) {
                    summaryItem(value: "\(store.communities.count)", title: "小区")
                    Divider().frame(height: 34)
                    summaryItem(value: "\(store.buildings.count)", title: "登记楼栋")
                    Divider().frame(height: 34)
                    summaryItem(value: "\(store.buildings.filter { $0.latitude != nil && $0.longitude != nil }.count)", title: "已采集位置")
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.up")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color(red: 0.55, green: 0.58, blue: 0.62))
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(.white, in: RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.10), radius: 16, y: 5)
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
    }

    private func summaryItem(value: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value).font(.system(size: 19, weight: .bold, design: .rounded)).foregroundStyle(Color(red: 0.16, green: 0.18, blue: 0.21))
            Text(title).font(.system(size: 10, weight: .medium)).foregroundStyle(Color(red: 0.52, green: 0.55, blue: 0.59))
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
        if let center {
            mapView.mapboxMap.setCamera(to: CameraOptions(center: center, zoom: 16))
        }
        context.coordinator.update(buildings: buildings)
        context.coordinator.update(polygons: polygons)
    }

    final class Coordinator {
        private var annotationManager: PointAnnotationManager?
        private var polygonManager: PolygonAnnotationManager?

        func attach(to mapView: MapView) {
            mapView.location.options.puckType = .puck2D()
            annotationManager = mapView.annotations.makePointAnnotationManager()
            polygonManager = mapView.annotations.makePolygonAnnotationManager()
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

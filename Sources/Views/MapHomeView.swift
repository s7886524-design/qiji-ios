import SwiftUI
import CoreLocation
import MapLibre

struct MapHomeView: View {
    @State private var area = DeliveryArea()
    @StateObject private var locationService = LocationService()
    @State private var showLocationDenied = false
    @State private var showCenterNotice = true

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                QijiMapView(center: area.center)
                    .ignoresSafeArea(edges: .bottom)

                VStack(spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("配送工作台")
                                .font(.headline)
                            Text("南昌 · 西湖区优先")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            locationService.locateNow()
                        } label: {
                            Label("定位", systemImage: "location.fill")
                                .font(.subheadline.weight(.medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(.ultraThinMaterial, in: Capsule())
                        }
                        Label("6 km", systemImage: "scope")
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(.ultraThinMaterial, in: Capsule())
                    }
                    .padding(14)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))

                    if showCenterNotice && area.center == nil {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "location.circle")
                                .font(.title3)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("等待确认配送中心")
                                    .font(.subheadline.weight(.semibold))
                                Text("首次使用时获取 GPS 定位，或在地图上设置中心。你发来的截图只用于参考，不会被当作精确坐标。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Button {
                                showCenterNotice = false
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.caption.weight(.semibold))
                            }
                        }
                        .padding(14)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
            .navigationBarHidden(true)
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
        }
    }
}

struct QijiMapView: UIViewRepresentable {
    let center: CLLocationCoordinate2D?

    func makeUIView(context: Context) -> MLNMapView {
        let styleURL = Bundle.main.url(forResource: "nanchang-osm-style", withExtension: "json")
        let mapView = MLNMapView(frame: .zero, styleURL: styleURL)
        mapView.logoView.isHidden = false
        mapView.attributionButton.isHidden = false
        // City-level fallback is only an initial viewport, never the user's delivery-center coordinate.
        mapView.setCenter(
            center ?? CLLocationCoordinate2D(latitude: 28.68, longitude: 115.88),
            zoomLevel: center == nil ? 11 : 14,
            animated: false
        )
        return mapView
    }

    func updateUIView(_ mapView: MLNMapView, context: Context) {
        if let center {
            mapView.setCenter(center, zoomLevel: 14, animated: true)
        }
    }
}

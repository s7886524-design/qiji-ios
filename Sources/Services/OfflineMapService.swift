import Foundation
import CoreLocation
import Combine
import MapboxMaps

@MainActor
final class OfflineMapService: ObservableObject {
    @Published private(set) var progress: Double = 0
    @Published private(set) var status = "尚未下载"
    @Published private(set) var isDownloading = false
    @Published private(set) var isDownloaded = false

    private let offlineManager = OfflineManager()
    private let tileStore = TileStore.default
    private let regionID = "qiji-nanchang-local-area-v1"
    private var styleDownload: Cancelable?
    private var tileDownload: Cancelable?

    init() {
        refreshStatus()
    }

    func refreshStatus() {
        tileStore.allTileRegions { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                if case .success(let regions) = result,
                   regions.contains(where: { $0.id == self.regionID }) {
                    self.isDownloaded = true
                    self.status = "离线地图已就绪"
                    self.progress = 1
                }
            }
        }
    }

    func download(center: CLLocationCoordinate2D, radiusKilometers: Double) {
        guard !isDownloading else { return }
        isDownloading = true
        progress = 0
        status = "正在准备地图样式…"

        let styleOptions = StylePackLoadOptions(
            glyphsRasterizationMode: .ideographsRasterizedLocally,
            metadata: ["app": "qiji", "region": "nanchang"]
        )!

        styleDownload = offlineManager.loadStylePack(
            for: .standard,
            loadOptions: styleOptions
        ) { [weak self] update in
            Task { @MainActor in
                self?.progress = min(0.2, 0.2 * Double(update.completedResourceCount) / Double(max(update.requiredResourceCount, 1)))
            }
        } completion: { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                switch result {
                case .success:
                    self.status = "正在下载道路与地图瓦片…"
                    self.startTileDownload(center: center, radiusKilometers: radiusKilometers)
                case .failure(let error):
                    self.finish(error: "地图样式下载失败：\\(error.localizedDescription)")
                }
            }
        }
    }

    private func startTileDownload(center: CLLocationCoordinate2D, radiusKilometers: Double) {
        let polygon = Polygon(center: center, radius: radiusKilometers * 1_000, vertices: 48)
        let descriptorOptions = TilesetDescriptorOptions(styleURI: .standard, zoomRange: 10...16, tilesets: nil)
        let descriptor = offlineManager.createTilesetDescriptor(for: descriptorOptions)
        let options = TileRegionLoadOptions(
            geometry: Geometry(polygon),
            descriptors: [descriptor],
            metadata: ["name": "骑迹离线地图", "radiusKm": radiusKilometers],
            acceptExpired: false
        )!

        tileDownload = tileStore.loadTileRegion(forId: regionID, loadOptions: options) { [weak self] update in
            let fraction = Double(update.completedResourceCount) / Double(max(update.requiredResourceCount, 1))
            Task { @MainActor in
                self?.progress = 0.2 + 0.8 * fraction
            }
        } completion: { [weak self] result in
            Task { @MainActor in
                switch result {
                case .success:
                    self?.isDownloaded = true
                    self?.finish(error: nil)
                case .failure(let error):
                    self?.finish(error: "地图瓦片下载失败：\\(error.localizedDescription)")
                }
            }
        }
    }

    func cancel() {
        styleDownload?.cancel()
        tileDownload?.cancel()
        finish(error: "已取消下载")
    }

    func remove() {
        tileStore.removeTileRegion(forId: regionID)
        offlineManager.removeStylePack(for: .standard)
        isDownloaded = false
        progress = 0
        status = "离线地图已移除"
    }

    private func finish(error: String?) {
        isDownloading = false
        styleDownload = nil
        tileDownload = nil
        if let error {
            status = error
        } else {
            progress = 1
            status = "离线地图已就绪"
        }
    }
}

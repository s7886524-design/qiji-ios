import Foundation
import CoreLocation
import Combine

final class RunRecorder: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var isRecording = false
    @Published private(set) var points: [TrackPoint] = []
    @Published private(set) var lastError: String?

    private let manager = CLLocationManager()
    private let defaultsKey = "qiji.savedTracks.v1"
    private var activePoints: [TrackPoint] = []

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 8
        manager.activityType = .automotiveNavigation
        manager.pausesLocationUpdatesAutomatically = false
    }

    func start() {
        guard CLLocationManager.locationServicesEnabled() else {
            lastError = "系统定位服务未开启"
            return
        }
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestAlwaysAuthorization()
        case .authorizedAlways:
            beginRecording()
        case .authorizedWhenInUse:
            lastError = "后台持续记录需要在系统设置中允许“始终”定位"
        case .denied, .restricted:
            lastError = "请在系统设置中允许骑迹使用定位"
        @unknown default:
            lastError = "无法确认定位权限"
        }
    }

    func stop() {
        guard isRecording else { return }
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        isRecording = false
        saveCompletedTrack()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedAlways && !isRecording {
            beginRecording()
        }
    }

    private func beginRecording() {
        guard !isRecording else { return }
        activePoints = []
        isRecording = true
        lastError = nil
        manager.allowsBackgroundLocationUpdates = true
        manager.startUpdatingLocation()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        for location in locations where location.horizontalAccuracy >= 0 && location.horizontalAccuracy <= 60 {
            activePoints.append(TrackPoint(
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude,
                timestamp: location.timestamp
            ))
        }
        points = activePoints
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        lastError = error.localizedDescription
    }

    private func saveCompletedTrack() {
        guard !activePoints.isEmpty else { return }
        var history = (try? JSONDecoder().decode([[TrackPoint]].self, from: UserDefaults.standard.data(forKey: defaultsKey) ?? Data())) ?? []
        history.append(activePoints)
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
        activePoints = []
        points = []
    }
}

struct TrackPoint: Codable, Equatable {
    var latitude: Double
    var longitude: Double
    var timestamp: Date
}

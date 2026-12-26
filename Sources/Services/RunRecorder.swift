import Foundation
import CoreLocation
import Combine

final class RunRecorder: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var isRecording = false
    @Published private(set) var points: [TrackPoint] = []
    @Published private(set) var savedTracks: [[TrackPoint]] = []
    @Published private(set) var lastError: String?

    private let manager = CLLocationManager()
    private let defaultsKey = "qiji.savedTracks.v1"
    private let activeTrackKey = "qiji.activeTrack.v1"
    private let activeFlagKey = "qiji.isRecording.v1"
    private var activePoints: [TrackPoint] = []
    private var awaitingAuthorization = false

    var distanceMeters: Double {
        guard activePoints.count > 1 else { return 0 }
        return zip(activePoints, activePoints.dropFirst()).reduce(0) { total, pair in
            let from = CLLocation(latitude: pair.0.latitude, longitude: pair.0.longitude)
            let to = CLLocation(latitude: pair.1.latitude, longitude: pair.1.longitude)
            let distance = from.distance(from: to)
            return total + (distance.isFinite && distance < 250 ? distance : 0)
        }
    }

    var elapsedSeconds: TimeInterval {
        guard let first = activePoints.first, let last = activePoints.last else { return 0 }
        return max(0, last.timestamp.timeIntervalSince(first.timestamp))
    }

    var savedTrackCount: Int { savedTracks.count }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 8
        manager.activityType = .fitness
        manager.pausesLocationUpdatesAutomatically = false
        savedTracks = (try? JSONDecoder().decode([[TrackPoint]].self, from: UserDefaults.standard.data(forKey: defaultsKey) ?? Data())) ?? []
        activePoints = (try? JSONDecoder().decode([TrackPoint].self, from: UserDefaults.standard.data(forKey: activeTrackKey) ?? Data())) ?? []
        points = activePoints

        if UserDefaults.standard.bool(forKey: activeFlagKey),
           manager.authorizationStatus == .authorizedAlways {
            beginRecording(resetTrack: false)
        }
    }

    func start() {
        guard CLLocationManager.locationServicesEnabled() else {
            lastError = "系统定位服务未开启"
            return
        }
        switch manager.authorizationStatus {
        case .notDetermined:
            awaitingAuthorization = true
            manager.requestAlwaysAuthorization()
        case .authorizedAlways:
            beginRecording(resetTrack: true)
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
        UserDefaults.standard.set(false, forKey: activeFlagKey)
        UserDefaults.standard.removeObject(forKey: activeTrackKey)
        saveCompletedTrack()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedAlways {
            if awaitingAuthorization {
                awaitingAuthorization = false
                beginRecording(resetTrack: true)
            } else if UserDefaults.standard.bool(forKey: activeFlagKey), !isRecording {
                beginRecording(resetTrack: false)
            }
        } else if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted {
            awaitingAuthorization = false
            lastError = "请在系统设置中允许骑迹使用定位"
        } else if manager.authorizationStatus == .authorizedWhenInUse && awaitingAuthorization {
            awaitingAuthorization = false
            lastError = "后台持续记录需要在系统设置中允许“始终”定位"
        }
    }

    private func beginRecording(resetTrack: Bool) {
        guard !isRecording else { return }
        if resetTrack {
            activePoints = []
            points = []
            persistActiveTrack()
        }
        isRecording = true
        lastError = nil
        UserDefaults.standard.set(true, forKey: activeFlagKey)
        manager.allowsBackgroundLocationUpdates = true
        manager.startUpdatingLocation()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        for location in locations where location.horizontalAccuracy >= 0 && location.horizontalAccuracy <= 60 {
            if let previous = activePoints.last {
                let previousLocation = CLLocation(latitude: previous.latitude, longitude: previous.longitude)
                let distance = previousLocation.distance(from: location)
                let elapsed = location.timestamp.timeIntervalSince(previous.timestamp)
                if elapsed <= 0 || (distance < 2 && elapsed < 15) { continue }
            }
            activePoints.append(TrackPoint(
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude,
                timestamp: location.timestamp
            ))
        }
        points = activePoints
        persistActiveTrack()
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        lastError = error.localizedDescription
    }

    private func persistActiveTrack() {
        guard let data = try? JSONEncoder().encode(activePoints) else { return }
        UserDefaults.standard.set(data, forKey: activeTrackKey)
    }

    private func saveCompletedTrack() {
        guard !activePoints.isEmpty else { return }
        savedTracks.append(activePoints)
        if savedTracks.count > 30 {
            savedTracks.removeFirst(savedTracks.count - 30)
        }
        if let data = try? JSONEncoder().encode(savedTracks) {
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

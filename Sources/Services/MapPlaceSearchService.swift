import Foundation
import MapKit
import CoreLocation

struct MapPlaceResult: Identifiable {
    let id: String
    let name: String
    let address: String
    let coordinate: CLLocationCoordinate2D
}

final class MapPlaceSearchService {
    func search(_ query: String, near center: CLLocationCoordinate2D?) async throws -> [MapPlaceResult] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        if let center {
            request.region = MKCoordinateRegion(
                center: center,
                latitudinalMeters: 12_000,
                longitudinalMeters: 12_000
            )
        }
        let response = try await MKLocalSearch(request: request).start()
        return response.mapItems.prefix(8).map { item in
            let placemark = item.placemark
            let parts = [placemark.locality, placemark.subLocality, placemark.thoroughfare, placemark.subThoroughfare]
                .compactMap { $0 }.filter { !$0.isEmpty }
            return MapPlaceResult(
                id: "\(item.name ?? "place")|\(placemark.coordinate.latitude)|\(placemark.coordinate.longitude)",
                name: item.name ?? "未命名地点",
                address: parts.joined(),
                coordinate: placemark.coordinate
            )
        }
    }
}

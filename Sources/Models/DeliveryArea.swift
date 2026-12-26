import Foundation
import CoreLocation

struct DeliveryArea: Codable, Equatable {
    var centerLatitude: Double?
    var centerLongitude: Double?

    var center: CLLocationCoordinate2D? {
        guard let latitude = centerLatitude,
              let longitude = centerLongitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    mutating func setCenter(_ coordinate: CLLocationCoordinate2D) {
        centerLatitude = coordinate.latitude
        centerLongitude = coordinate.longitude
    }
}

struct ResidentialCommunity: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var notes: String = ""
    // GeoJSON outer ring: each point is [longitude, latitude].
    var boundary: [[Double]]? = nil
}

struct DeliveryBuilding: Identifiable, Codable, Equatable {
    enum Verification: String, Codable {
        case verified
        case mapFootprintOnly
        case needsReview
        case userCorrected
    }

    var id: UUID = UUID()
    var communityID: UUID
    var buildingNumber: String
    var latitude: Double?
    var longitude: Double?
    var verification: Verification = .needsReview
    var notes: String = ""
    // GeoJSON outer ring: each point is [longitude, latitude].
    var boundary: [[Double]]? = nil
}

struct BuildingEntrance: Identifiable, Codable, Equatable {
    enum Kind: String, Codable {
        case pedestrian
        case vehicle
        case undergroundGarage
        case parking
    }

    var id: UUID = UUID()
    var buildingID: UUID
    var name: String
    var kind: Kind
    var latitude: Double
    var longitude: Double
    var notes: String = ""

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

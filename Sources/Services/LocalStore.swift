import Foundation
import CoreLocation
import Combine
import CoreFoundation

final class LocalStore: ObservableObject {
    @Published private(set) var communities: [ResidentialCommunity] = []
    @Published private(set) var buildings: [DeliveryBuilding] = []
    @Published private(set) var entrances: [BuildingEntrance] = []
    @Published private(set) var orders: [DeliveryOrder] = []

    private let fileURL: URL

    init() {
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        fileURL = directory.appendingPathComponent("qiji-data.json")
        load()
        loadOrders()
    }

    func addCommunity(name: String, notes: String = "") {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        communities.append(ResidentialCommunity(name: value, notes: notes))
        save()
    }

    func addBuilding(communityID: UUID, number: String, latitude: Double? = nil, longitude: Double? = nil) {
        let value = number.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, communities.contains(where: { $0.id == communityID }) else { return }
        buildings.append(DeliveryBuilding(
            communityID: communityID,
            buildingNumber: value,
            latitude: latitude,
            longitude: longitude,
            verification: latitude == nil ? .needsReview : .userCorrected
        ))
        save()
    }

    func updateBuildingCoordinate(buildingID: UUID, latitude: Double, longitude: Double) {
        guard let index = buildings.firstIndex(where: { $0.id == buildingID }) else { return }
        buildings[index].latitude = latitude
        buildings[index].longitude = longitude
        buildings[index].verification = .userCorrected
        save()
    }

    func updateBuildingNumber(buildingID: UUID, number: String) {
        guard let index = buildings.firstIndex(where: { $0.id == buildingID }) else { return }
        let value = number.trimmingCharacters(in: .whitespacesAndNewlines)
        buildings[index].buildingNumber = value
        buildings[index].verification = .userCorrected
        save()
    }

    func addEntrance(buildingID: UUID, name: String, kind: BuildingEntrance.Kind, coordinate: (Double, Double), notes: String = "") {
        guard buildings.contains(where: { $0.id == buildingID }) else { return }
        entrances.append(BuildingEntrance(
            buildingID: buildingID,
            name: name,
            kind: kind,
            latitude: coordinate.0,
            longitude: coordinate.1,
            notes: notes
        ))
        save()
    }

    func saveOrders(_ values: [DeliveryOrder]) {
        var known = Set(orders.compactMap {
            let value = $0.orderNumber.trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? nil : value.uppercased()
        })
        for value in values {
            let key = value.orderNumber.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if !key.isEmpty {
                guard !known.contains(key) else { continue }
                known.insert(key)
            }
            // Keep manually reviewed records even when OCR could not read an order ID.
            orders.append(value)
        }
        persistOrders()
    }

    @discardableResult
    func updateOrder(_ updated: DeliveryOrder) -> Bool {
        guard let index = orders.firstIndex(where: { $0.id == updated.id }) else { return false }
        let newNumber = updated.orderNumber.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if !newNumber.isEmpty && orders.contains(where: {
            $0.id != updated.id &&
            $0.orderNumber.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == newNumber
        }) {
            return false
        }
        var value = updated
        value.orderNumber = value.orderNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        value.address = value.address.trimmingCharacters(in: .whitespacesAndNewlines)
        value.needsReview = false
        orders[index] = value
        persistOrders()
        return true
    }

    func deleteOrder(id: UUID) {
        orders.removeAll { $0.id == id }
        persistOrders()
    }

    private func loadOrders() {
        let url = fileURL.deletingLastPathComponent().appendingPathComponent("qiji-orders.json")
        guard let data = try? Data(contentsOf: url), let values = try? JSONDecoder().decode([DeliveryOrder].self, from: data) else { return }
        orders = values
    }

    private func persistOrders() {
        let url = fileURL.deletingLastPathComponent().appendingPathComponent("qiji-orders.json")
        guard let data = try? JSONEncoder().encode(orders) else { return }
        try? data.write(to: url, options: .atomic)
    }

    func routingEntrance(for building: DeliveryBuilding) -> BuildingEntrance? {
        let candidates = entrances.filter {
            $0.buildingID == building.id &&
            ($0.kind == .vehicle || $0.kind == .parking || $0.kind == .undergroundGarage)
        }
        guard !candidates.isEmpty else { return nil }
        guard let latitude = building.latitude, let longitude = building.longitude else {
            return candidates.first
        }
        let buildingLocation = CLLocation(latitude: latitude, longitude: longitude)
        return candidates.min {
            buildingLocation.distance(from: CLLocation(latitude: $0.latitude, longitude: $0.longitude)) <
            buildingLocation.distance(from: CLLocation(latitude: $1.latitude, longitude: $1.longitude))
        }
    }

    func matchingBuilding(communityName: String, buildingNumber: String) -> DeliveryBuilding? {
        let wantedBuilding = normalizeLocationText(buildingNumber)
        guard !wantedBuilding.isEmpty else { return nil }
        let candidates = buildings.filter { candidate in
            normalizeLocationText(candidate.buildingNumber) == wantedBuilding
        }
        let wantedCommunity = normalizeLocationText(communityName)
        if !wantedCommunity.isEmpty {
            let exact = candidates.filter { candidate in
                guard let community = communities.first(where: { $0.id == candidate.communityID }) else { return false }
                return normalizeLocationText(community.name) == wantedCommunity
            }
            return exact.count == 1 ? exact[0] : nil
        }
        // If the community is missing, only link when the building number is globally unique.
        return candidates.count == 1 ? candidates[0] : nil
    }

    private func normalizeLocationText(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .filter { !$0.isWhitespace && !"，,。.;；、".contains($0) }
    }


    @discardableResult
    func importGeoJSON(_ data: Data) throws -> (communities: Int, buildings: Int, updatedCommunities: Int, updatedBuildings: Int) {
        let root = try JSONSerialization.jsonObject(with: data)
        guard let collection = root as? [String: Any],
              (collection["type"] as? String) == "FeatureCollection",
              let features = collection["features"] as? [[String: Any]],
              !features.isEmpty else {
            throw GeoJSONImportError.invalidFile
        }

        var importedCommunities = 0
        var importedBuildings = 0
        var updatedCommunities = 0
        var updatedBuildings = 0
        var processedFeatures = 0

        func value(_ keys: [String], in properties: [String: Any]) -> String {
            for key in keys {
                if let string = properties[key] as? String,
                   !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return string.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                if let number = properties[key] as? NSNumber,
                   CFGetTypeID(number) != CFBooleanGetTypeID() {
                    return number.stringValue
                }
            }
            return ""
        }

        for feature in features {
            guard let geometry = feature["geometry"] as? [String: Any],
                  let geometryType = geometry["type"] as? String,
                  let rawCoordinates = geometry["coordinates"] else { continue }
            let properties = feature["properties"] as? [String: Any] ?? [:]
            let ring = Self.outerRing(from: rawCoordinates, geometryType: geometryType)
            guard ring.count >= 4 else { continue }

            let kind = value(["kind", "feature_type", "type", "class"], in: properties)
                .lowercased()
                .replacingOccurrences(of: "_", with: "")
                .replacingOccurrences(of: "-", with: "")
                .replacingOccurrences(of: " ", with: "")
            let name = value(["name", "community_name", "residential_name"], in: properties)
            let communityName = value(
                ["community", "community_name", "residential", "residential_name", "complex", "estate"],
                in: properties
            )
            let number = value(
                ["building_number", "building_no", "building", "building_name", "addr:housenumber", "ref"],
                in: properties
            )
            let isCommunity = ["community", "residentialcommunity", "小区", "residential", "neighborhood"].contains(kind)
                || (kind.isEmpty && !name.isEmpty && number.isEmpty)
            let isBuilding = ["building", "footprint", "buildingoutline", "buildingpolygon", "楼栋", "建筑"].contains(kind)
                || (!number.isEmpty && !communityName.isEmpty)

            if isCommunity {
                guard !name.isEmpty else { continue }
                processedFeatures += 1
                if let index = communities.firstIndex(where: { Self.normalized($0.name) == Self.normalized(name) }) {
                    communities[index].boundary = ring
                    updatedCommunities += 1
                } else {
                    communities.append(ResidentialCommunity(name: name, boundary: ring))
                    importedCommunities += 1
                }
                continue
            }

            guard isBuilding else { continue }
            let resolvedCommunityName = !communityName.isEmpty ? communityName : name
            guard !resolvedCommunityName.isEmpty else { continue }
            processedFeatures += 1

            let communityID: UUID
            if let existing = communities.first(where: { Self.normalized($0.name) == Self.normalized(resolvedCommunityName) }) {
                communityID = existing.id
            } else {
                let created = ResidentialCommunity(name: resolvedCommunityName)
                communities.append(created)
                communityID = created.id
                importedCommunities += 1
            }

            let points = ring.compactMap { pair -> CLLocationCoordinate2D? in
                guard pair.count >= 2 else { return nil }
                return CLLocationCoordinate2D(latitude: pair[1], longitude: pair[0])
            }
            let center = Self.center(of: points)
            let existingIndex: Int?
            if number.isEmpty {
                let first = ring[0]
                existingIndex = buildings.firstIndex(where: { building in
                    guard building.communityID == communityID,
                          building.buildingNumber.isEmpty,
                          let oldRing = building.boundary,
                          let oldFirst = oldRing.first, oldFirst.count >= 2 else { return false }
                    return abs(oldFirst[0] - first[0]) < 0.0000001 &&
                        abs(oldFirst[1] - first[1]) < 0.0000001
                })
            } else {
                existingIndex = buildings.firstIndex(where: {
                    $0.communityID == communityID && Self.normalized($0.buildingNumber) == Self.normalized(number)
                })
            }

            if let index = existingIndex {
                buildings[index].boundary = ring
                buildings[index].latitude = center.latitude
                buildings[index].longitude = center.longitude
                if !number.isEmpty { buildings[index].buildingNumber = number }
                if buildings[index].buildingNumber.isEmpty {
                    buildings[index].verification = .mapFootprintOnly
                }
                updatedBuildings += 1
            } else {
                buildings.append(DeliveryBuilding(
                    communityID: communityID,
                    buildingNumber: number,
                    latitude: center.latitude,
                    longitude: center.longitude,
                    verification: number.isEmpty ? .mapFootprintOnly : .needsReview,
                    boundary: ring
                ))
                importedBuildings += 1
            }
        }

        guard processedFeatures > 0 else {
            throw GeoJSONImportError.noSupportedFeatures
        }
        save()
        return (importedCommunities, importedBuildings, updatedCommunities, updatedBuildings)
    }

    private static func outerRing(from raw: Any, geometryType: String) -> [[Double]] {
        let coordinates: Any
        switch geometryType {
        case "Polygon":
            guard let polygon = raw as? [Any], let outer = polygon.first else { return [] }
            coordinates = outer
        case "MultiPolygon":
            guard let polygons = raw as? [Any],
                  let firstPolygon = polygons.first as? [Any],
                  let outer = firstPolygon.first else { return [] }
            coordinates = outer
        default:
            return []
        }
        guard let values = coordinates as? [[NSNumber]] else { return [] }
        return values.compactMap { pair in
            guard pair.count >= 2 else { return nil }
            let longitude = pair[0].doubleValue
            let latitude = pair[1].doubleValue
            guard longitude.isFinite, latitude.isFinite,
                  (-180...180).contains(longitude), (-90...90).contains(latitude) else { return nil }
            return [longitude, latitude]
        }
    }

    private static func center(of points: [CLLocationCoordinate2D]) -> CLLocationCoordinate2D {
        let values = points.dropLast(points.first?.latitude == points.last?.latitude ? 1 : 0)
        guard !values.isEmpty else { return points[0] }
        return CLLocationCoordinate2D(
            latitude: values.map(\.latitude).reduce(0, +) / Double(values.count),
            longitude: values.map(\.longitude).reduce(0, +) / Double(values.count)
        )
    }

    private static func normalized(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            .filter { !$0.isWhitespace && !"，,。.;；、".contains($0) }
    }

    enum GeoJSONImportError: LocalizedError {
        case invalidFile
        case noSupportedFeatures

        var errorDescription: String? {
            switch self {
            case .invalidFile: return "文件不是有效的 GeoJSON FeatureCollection。"
            case .noSupportedFeatures: return "没有找到可识别的小区或楼栋面数据。请检查 properties.kind、name 和 geometry。"
            }
        }
    }

    func refresh() {
        load()
        loadOrders()
    }

    func communityName(for building: DeliveryBuilding) -> String {
        communities.first(where: { $0.id == building.communityID })?.name ?? "未归类小区"
    }

    private struct Snapshot: Codable {
        var communities: [ResidentialCommunity]
        var buildings: [DeliveryBuilding]
        var entrances: [BuildingEntrance]
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        communities = snapshot.communities
        buildings = snapshot.buildings
        entrances = snapshot.entrances
    }

    private func save() {
        let snapshot = Snapshot(communities: communities, buildings: buildings, entrances: entrances)
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}

import Foundation
import CoreLocation
import Combine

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

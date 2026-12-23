import Foundation
import Combine

final class LocalStore: ObservableObject {
    @Published private(set) var communities: [ResidentialCommunity] = []
    @Published private(set) var buildings: [DeliveryBuilding] = []
    @Published private(set) var entrances: [BuildingEntrance] = []

    private let fileURL: URL

    init() {
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        fileURL = directory.appendingPathComponent("qiji-data.json")
        load()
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

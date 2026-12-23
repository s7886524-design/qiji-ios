import Foundation
import CoreLocation

struct PlannedDeliveryStop: Identifiable {
    let id: String
    let group: DeliveryStopGroup
    let building: DeliveryBuilding
    let entrance: BuildingEntrance?
    let latitude: Double
    let longitude: Double

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

struct DeliveryRoutePlan {
    let orderedStops: [PlannedDeliveryStop]
    let unlocatedGroups: [DeliveryStopGroup]
    let usedCurrentLocation: Bool
    let totalStraightLineMeters: Double

    static func build(
        groups: [DeliveryStopGroup],
        store: LocalStore,
        start: CLLocationCoordinate2D?
    ) -> DeliveryRoutePlan {
        var located: [PlannedDeliveryStop] = []
        var unlocated: [DeliveryStopGroup] = []

        for group in groups {
            guard let building = store.matchingBuilding(
                communityName: group.community,
                buildingNumber: group.building
            ), let latitude = building.latitude,
               let longitude = building.longitude else {
                unlocated.append(group)
                continue
            }
            located.append(PlannedDeliveryStop(
                id: group.id,
                group: group,
                building: building,
                entrance: store.routingEntrance(for: building),
                latitude: latitude,
                longitude: longitude
            ))
        }

        guard !located.isEmpty else {
            return DeliveryRoutePlan(
                orderedStops: [],
                unlocatedGroups: unlocated,
                usedCurrentLocation: start != nil,
                totalStraightLineMeters: 0
            )
        }

        var remaining = located
        var ordered: [PlannedDeliveryStop] = []
        var cursor = start
        var distance: CLLocationDistance = 0

        if cursor == nil {
            // Stable first stop when no GPS start is available; subsequent stops use nearest-neighbor.
            remaining.sort { $0.group.title.localizedStandardCompare($1.group.title) == .orderedAscending }
        }

        while !remaining.isEmpty {
            let nextIndex: Int
            if let cursor {
                nextIndex = remaining.indices.min { lhsIndex, rhsIndex in
                    let lhs = CLLocation(latitude: remaining[lhsIndex].latitude, longitude: remaining[lhsIndex].longitude)
                        .distance(from: CLLocation(latitude: cursor.latitude, longitude: cursor.longitude))
                    let rhs = CLLocation(latitude: remaining[rhsIndex].latitude, longitude: remaining[rhsIndex].longitude)
                        .distance(from: CLLocation(latitude: cursor.latitude, longitude: cursor.longitude))
                    return lhs < rhs
                } ?? remaining.startIndex
            } else {
                nextIndex = remaining.startIndex
            }

            let next = remaining.remove(at: nextIndex)
            if let cursor {
                distance += CLLocation(latitude: cursor.latitude, longitude: cursor.longitude)
                    .distance(from: CLLocation(latitude: next.latitude, longitude: next.longitude))
            }
            ordered.append(next)
            cursor = next.coordinate
        }

        return DeliveryRoutePlan(
            orderedStops: ordered,
            unlocatedGroups: unlocated,
            usedCurrentLocation: start != nil,
            totalStraightLineMeters: distance
        )
    }
}

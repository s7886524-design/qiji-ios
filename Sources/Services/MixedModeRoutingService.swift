import Foundation
import CoreLocation

enum MixedTravelMode: String {
    case cycling = "bicycle"
    case walking = "pedestrian"

    var title: String {
        switch self {
        case .cycling: return "骑行"
        case .walking: return "步行"
        }
    }

    var symbol: String {
        switch self {
        case .cycling: return "bicycle"
        case .walking: return "figure.walk"
        }
    }
}

struct MixedModeRouteLeg: Identifiable {
    let id = UUID()
    let mode: MixedTravelMode
    let fromTitle: String
    let toTitle: String
    let distanceMeters: Double
    let durationSeconds: Double
    let instructions: [String]
    let coordinates: [CLLocationCoordinate2D]
}

struct MixedModeRoutePlan {
    let stopPlan: DeliveryRoutePlan
    let legs: [MixedModeRouteLeg]

    var totalDistanceMeters: Double {
        legs.reduce(0) { $0 + $1.distanceMeters }
    }

    var totalDurationSeconds: Double {
        legs.reduce(0) { $0 + $1.durationSeconds }
    }
}

enum MixedRouteError: LocalizedError {
    case invalidResponse
    case serviceUnavailable(Int)
    case noRoute

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "路线服务返回的数据无法识别，请稍后重试。"
        case .serviceUnavailable(let status):
            return status == 429
                ? "路线服务请求过于频繁，请稍后再试。"
                : "路线服务暂时不可用（\(status)），请检查网络后重试。"
        case .noRoute:
            return "道路数据中没有找到可通行路线。请检查楼栋坐标和入口位置。"
        }
    }
}

/// Requests real bicycle and pedestrian paths from Valhalla.
/// The public OSM demo endpoint is rate-limited; it is a starter endpoint, not a guaranteed production SLA.
final class MixedModeRoutingService {
    private let endpoint = URL(string: "https://valhalla1.openstreetmap.de/route")!

    func build(
        stopPlan: DeliveryRoutePlan,
        start: CLLocationCoordinate2D?
    ) async throws -> MixedModeRoutePlan {
        let stops = stopPlan.orderedStops
        guard !stops.isEmpty else {
            return MixedModeRoutePlan(stopPlan: stopPlan, legs: [])
        }

        var legs: [MixedModeRouteLeg] = []
        let first = stops[0]
        let firstAccess = first.entrance?.coordinate ?? first.coordinate

        if let start {
            if let leg = try await route(
                from: start,
                to: firstAccess,
                mode: .cycling,
                fromTitle: "当前位置",
                toTitle: first.entrance?.name ?? first.group.title
            ) {
                legs.append(leg)
            }
            if first.entrance != nil,
               let leg = try await route(
                    from: firstAccess,
                    to: first.coordinate,
                    mode: .walking,
                    fromTitle: first.entrance?.name ?? "停车/车辆入口",
                    toTitle: first.group.title
               ) {
                legs.append(leg)
            }
        }

        if stops.count > 1 {
            for index in 1..<stops.count {
                let previous = stops[index - 1]
                let next = stops[index]
                let sameCommunity = previous.building.communityID == next.building.communityID

                if sameCommunity {
                    if let leg = try await route(
                        from: previous.coordinate,
                        to: next.coordinate,
                        mode: .walking,
                        fromTitle: previous.group.title,
                        toTitle: next.group.title
                    ) {
                        legs.append(leg)
                    }
                    continue
                }

                let departure = previous.entrance?.coordinate ?? previous.coordinate
                if previous.entrance != nil,
                   let leg = try await route(
                        from: previous.coordinate,
                        to: departure,
                        mode: .walking,
                        fromTitle: previous.group.title,
                        toTitle: previous.entrance?.name ?? "车辆入口"
                   ) {
                    legs.append(leg)
                }

                let arrival = next.entrance?.coordinate ?? next.coordinate
                if let leg = try await route(
                    from: departure,
                    to: arrival,
                    mode: .cycling,
                    fromTitle: previous.entrance?.name ?? previous.group.title,
                    toTitle: next.entrance?.name ?? next.group.title
                ) {
                    legs.append(leg)
                }

                if next.entrance != nil,
                   let leg = try await route(
                        from: arrival,
                        to: next.coordinate,
                        mode: .walking,
                        fromTitle: next.entrance?.name ?? "停车/车辆入口",
                        toTitle: next.group.title
                   ) {
                    legs.append(leg)
                }
            }
        }

        return MixedModeRoutePlan(stopPlan: stopPlan, legs: legs)
    }

    /// Plans a searched destination using a nearby saved entrance as the bike-to-walk transfer point.
    /// If no verified local entrance is close enough, chooses the faster practical mode for the whole trip.
    func buildToDestination(
        from start: CLLocationCoordinate2D,
        destination: CLLocationCoordinate2D,
        destinationTitle: String,
        entrances: [BuildingEntrance]
    ) async throws -> [MixedModeRouteLeg] {
        let directDistance = CLLocation(latitude: start.latitude, longitude: start.longitude)
            .distance(from: CLLocation(latitude: destination.latitude, longitude: destination.longitude))
        guard directDistance > 8 else { return [] }

        let nearbyEntrance = entrances
            .map { entrance -> (BuildingEntrance, CLLocationDistance) in
                let distance = CLLocation(latitude: entrance.latitude, longitude: entrance.longitude).distance(from: CLLocation(latitude: destination.latitude, longitude: destination.longitude))
                return (entrance, distance)
            }
            .filter { $0.1 <= 350 }
            .min { $0.1 < $1.1 }?.0

        if let entrance = nearbyEntrance {
            var legs: [MixedModeRouteLeg] = []
            if CLLocation(latitude: start.latitude, longitude: start.longitude).distance(from: CLLocation(latitude: entrance.latitude, longitude: entrance.longitude)) > 8,
               let cycling = try await route(
                    from: start, to: entrance.coordinate, mode: .cycling,
                    fromTitle: "当前位置", toTitle: entrance.name
               ) {
                legs.append(cycling)
            }
            if CLLocation(latitude: entrance.latitude, longitude: entrance.longitude).distance(from: CLLocation(latitude: destination.latitude, longitude: destination.longitude)) > 8,
               let walking = try await route(
                    from: entrance.coordinate, to: destination, mode: .walking,
                    fromTitle: entrance.name, toTitle: destinationTitle
               ) {
                legs.append(walking)
            }
            if !legs.isEmpty { return legs }
        }

        let mode: MixedTravelMode = directDistance <= 600 ? .walking : .cycling
        guard let leg = try await route(
            from: start, to: destination, mode: mode,
            fromTitle: "当前位置", toTitle: destinationTitle
        ) else { return [] }
        return [leg]
    }

    private func route(
        from start: CLLocationCoordinate2D,
        to end: CLLocationCoordinate2D,
        mode: MixedTravelMode,
        fromTitle: String,
        toTitle: String
    ) async throws -> MixedModeRouteLeg? {
        let directDistance = CLLocation(latitude: start.latitude, longitude: start.longitude)
            .distance(from: CLLocation(latitude: end.latitude, longitude: end.longitude))
        guard directDistance > 8 else { return nil }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("qiji-ios", forHTTPHeaderField: "X-Client-Id")

        let payload: [String: Any] = [
            "locations": [
                ["lat": start.latitude, "lon": start.longitude, "type": "break"],
                ["lat": end.latitude, "lon": end.longitude, "type": "break"]
            ],
            "costing": mode.rawValue,
            "units": "kilometers",
            "shape_format": "polyline6",
            "directions_options": ["units": "kilometers"]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw MixedRouteError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw MixedRouteError.serviceUnavailable(http.statusCode)
        }
        guard
            let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let trip = root["trip"] as? [String: Any],
            let routeLegs = trip["legs"] as? [[String: Any]],
            let firstLeg = routeLegs.first,
            let summary = firstLeg["summary"] as? [String: Any]
        else {
            throw MixedRouteError.noRoute
        }

        let lengthKilometers = summary["length"] as? Double ?? 0
        let duration = summary["time"] as? Double ?? 0
        let encodedShape = firstLeg["shape"] as? String ?? ""
        let coordinates = Self.decodePolyline6(encodedShape)
        let maneuvers = (firstLeg["maneuvers"] as? [[String: Any]] ?? [])
            .compactMap { $0["instruction"] as? String }
            .filter { !$0.isEmpty }

        return MixedModeRouteLeg(
            mode: mode,
            fromTitle: fromTitle,
            toTitle: toTitle,
            distanceMeters: lengthKilometers * 1000,
            durationSeconds: duration,
            instructions: maneuvers,
            coordinates: coordinates
        )
    }

    private static func decodePolyline6(_ encoded: String) -> [CLLocationCoordinate2D] {
        let bytes = Array(encoded.utf8)
        var index = 0
        var latitude = 0
        var longitude = 0
        var result: [CLLocationCoordinate2D] = []

        func nextDelta() -> Int? {
            var value = 0
            var shift = 0
            while index < bytes.count {
                let byte = Int(bytes[index]) - 63
                index += 1
                value |= (byte & 0x1f) << shift
                shift += 5
                if byte < 0x20 {
                    return (value & 1) == 1 ? ~(value >> 1) : (value >> 1)
                }
            }
            return nil
        }

        while index < bytes.count {
            guard let latDelta = nextDelta(),
                  let lonDelta = nextDelta() else { break }
            latitude += latDelta
            longitude += lonDelta
            result.append(CLLocationCoordinate2D(
                latitude: Double(latitude) / 1_000_000,
                longitude: Double(longitude) / 1_000_000
            ))
        }
        return result
    }
}

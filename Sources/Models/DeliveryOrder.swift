import Foundation

struct DeliveryOrder: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var orderNumber: String
    var recipient: String = ""
    var phone: String = ""
    var address: String = ""
    var community: String = ""
    var building: String = ""
    var room: String = ""
    var notes: String = ""
    var rawText: String = ""
    var needsReview: Bool = true
}

/// A route stop is one physical building. Orders remain separate inside the stop.
struct DeliveryStopGroup: Identifiable {
    let id: String
    let title: String
    let community: String
    let building: String
    let address: String
    let orders: [DeliveryOrder]

    static func make(from orders: [DeliveryOrder]) -> [DeliveryStopGroup] {
        var buckets: [String: [DeliveryOrder]] = [:]

        for order in orders {
            let community = normalized(order.community)
            let building = normalized(order.building)
            let address = normalized(order.address)

            // Never merge every "3栋" from different/unknown communities.
            let key: String
            if !building.isEmpty && !community.isEmpty {
                key = "community|\(community)|building|\(building)"
            } else if !building.isEmpty && !address.isEmpty {
                key = "address|\(address)|building|\(building)"
            } else {
                // Without enough location detail, keep the order as its own stop.
                key = "order|\(order.id.uuidString)"
            }
            buckets[key, default: []].append(order)
        }

        return buckets.map { key, values in
            let first = values[0]
            let community = first.community.trimmingCharacters(in: .whitespacesAndNewlines)
            let building = first.building.trimmingCharacters(in: .whitespacesAndNewlines)
            let address = first.address.trimmingCharacters(in: .whitespacesAndNewlines)
            let title: String
            if !community.isEmpty && !building.isEmpty {
                title = "\(community) · \(building)"
            } else if !address.isEmpty && !building.isEmpty {
                title = "\(address) · \(building)"
            } else {
                title = "待确认楼栋 · \(first.orderNumber.isEmpty ? "未填写单号" : first.orderNumber)"
            }
            return DeliveryStopGroup(
                id: key,
                title: title,
                community: community,
                building: building,
                address: address,
                orders: values.sorted { $0.room.localizedStandardCompare($1.room) == .orderedAscending }
            )
        }
        .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    private static func normalized(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .filter { !$0.isWhitespace && !"，,。.;；、".contains($0) }
    }
}

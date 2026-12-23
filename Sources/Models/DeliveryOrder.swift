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

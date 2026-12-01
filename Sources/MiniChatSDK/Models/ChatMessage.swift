import Foundation

struct ChatMessage: Equatable {
    enum DeliveryStatus: Equatable {
        case queued
        case sending
        case sent
        case failed
    }

    enum Kind: Equatable {
        case outgoing(DeliveryStatus)
        case incoming(relatedOutgoingID: UUID)
    }

    let id: UUID
    let text: String
    var kind: Kind
}

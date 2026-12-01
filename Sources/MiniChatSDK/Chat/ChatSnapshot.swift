struct ChatSnapshot: Equatable {
    let messages: [ChatMessage]
    let connection: ConnectionState
    let reconnectAttempt: Int?
    let draft: String
    let canSend: Bool
    let validationMessage: String?
    let nonfatalError: String?
}

import Foundation

struct EchoEnvelope: Codable, Equatable {
    enum FrameError: Error, Equatable {
        case frameTooLarge
        case invalidUTF8
    }

    static let maximumFrameBytes = 64 * 1024

    let id: UUID
    let text: String

    func encodeTextFrame() throws -> String {
        let data = try JSONEncoder().encode(self)
        guard data.count <= Self.maximumFrameBytes else {
            throw FrameError.frameTooLarge
        }
        guard let frame = String(bytes: data, encoding: .utf8) else {
            throw FrameError.invalidUTF8
        }
        return frame
    }

    static func decodeTextFrame(_ frame: String) throws -> Self {
        guard frame.utf8.count <= maximumFrameBytes else {
            throw FrameError.frameTooLarge
        }
        return try JSONDecoder().decode(Self.self, from: Data(frame.utf8))
    }
}

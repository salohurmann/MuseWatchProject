import Foundation

enum MuseState: String, Codable {
    case idle
    case listening
    case thinking
    case speaking
    case error
}

struct TranscriptItem: Identifiable, Equatable {
    let id = UUID()
    let role: String   // "user" | "assistant"
    let text: String
    let date = Date()
}

struct ServerEvent: Codable {
    let type: String
    let value: String?
    let role: String?
    let text: String?
}

struct ClientCommand: Codable {
    let type: String
}

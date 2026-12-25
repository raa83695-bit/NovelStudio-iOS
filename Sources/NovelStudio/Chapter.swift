import Foundation

struct Chapter: Decodable {
    let title: String
    let cover: Data
    let parts: [String]
}

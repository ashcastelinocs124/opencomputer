import Foundation

enum Config {
    static let maxTokens = 2048
    static let apiTimeout: TimeInterval = 120
    static let heavyModel = "gpt-5"
    static let lightModel = "gpt-4o"
    static let mappingModel = "gpt-4o-mini"

    static var apiKey: String? {
        let supportDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/OpenComputer")
        let envFile = supportDir.appendingPathComponent(".env")

        guard let contents = try? String(contentsOf: envFile, encoding: .utf8) else {
            return nil
        }

        for line in contents.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("OPENAI_API_KEY=") {
                let value = String(trimmed.dropFirst("OPENAI_API_KEY=".count))
                let cleaned = value.trimmingCharacters(in: .whitespaces)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                return cleaned.isEmpty ? nil : cleaned
            }
        }
        return nil
    }
}

import Foundation

enum ArgumentParser {
    static func parse(_ input: String) -> [String] {
        var arguments: [String] = []
        var current = ""
        var quote: Character?

        for character in input {
            if character == "\"" || character == "'" {
                if quote == character {
                    quote = nil
                } else if quote == nil {
                    quote = character
                } else {
                    current.append(character)
                }
            } else if character.isWhitespace && quote == nil {
                if !current.isEmpty {
                    arguments.append(current)
                    current = ""
                }
            } else {
                current.append(character)
            }
        }

        if !current.isEmpty {
            arguments.append(current)
        }
        return arguments
    }
}

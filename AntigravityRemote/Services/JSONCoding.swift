import Foundation

enum JSONCoding {
    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        return try makeDecoder().decode(type, from: data)
    }
}

extension KeyedDecodingContainer {
    func lenientString(_ key: Key) -> String? {
        if let outer = try? decodeIfPresent(String.self, forKey: key), let text = outer {
            return text
        }
        if let outer = try? decodeIfPresent(Int.self, forKey: key), let number = outer {
            return String(number)
        }
        if let outer = try? decodeIfPresent(Double.self, forKey: key), let number = outer {
            return String(number)
        }
        if let outer = try? decodeIfPresent(Bool.self, forKey: key), let flag = outer {
            return flag ? "true" : "false"
        }
        return nil
    }

    func lenientBool(_ key: Key) -> Bool? {
        if let outer = try? decodeIfPresent(Bool.self, forKey: key), let flag = outer {
            return flag
        }
        if let outer = try? decodeIfPresent(Int.self, forKey: key), let number = outer {
            return number != 0
        }
        if let outer = try? decodeIfPresent(String.self, forKey: key), let text = outer {
            let lowered = text.lowercased()
            if ["true", "1", "yes", "y"].contains(lowered) { return true }
            if ["false", "0", "no", "n"].contains(lowered) { return false }
        }
        return nil
    }

    func lenientInt(_ key: Key) -> Int? {
        if let outer = try? decodeIfPresent(Int.self, forKey: key), let number = outer {
            return number
        }
        if let outer = try? decodeIfPresent(String.self, forKey: key), let text = outer {
            return Int(text)
        }
        return nil
    }
}

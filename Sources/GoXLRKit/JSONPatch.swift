import Foundation

/// Pointeur JSON (RFC 6901). `""` désigne le document entier.
public struct JSONPointer: Sendable, Equatable, CustomStringConvertible {
    public var tokens: [String]

    public init(tokens: [String]) {
        self.tokens = tokens
    }

    public init(_ text: String) throws {
        // Découpage par scalaires Unicode et non par caractères : un « / » suivi d'un accent
        // combinant forme un seul caractère Swift et ne serait pas vu comme séparateur.
        let scalars = text.unicodeScalars
        guard let first = scalars.first else {
            tokens = []
            return
        }
        guard first == "/" else { throw JSONPatchError.invalidPointer(text) }
        tokens = scalars.dropFirst().split(separator: "/", omittingEmptySubsequences: false).map { part in
            var token = String.UnicodeScalarView()
            var pendingTilde = false
            for scalar in part {
                if pendingTilde {
                    pendingTilde = false
                    switch scalar {
                    case "0": token.append("~")
                    case "1": token.append("/")
                    default:
                        token.append("~")
                        if scalar == "~" { pendingTilde = true } else { token.append(scalar) }
                    }
                } else if scalar == "~" {
                    pendingTilde = true
                } else {
                    token.append(scalar)
                }
            }
            if pendingTilde { token.append("~") }
            return String(token)
        }
    }

    public var description: String {
        var out = String.UnicodeScalarView()
        for token in tokens {
            out.append("/")
            for scalar in token.unicodeScalars {
                switch scalar {
                case "~": out.append(contentsOf: "~0".unicodeScalars)
                case "/": out.append(contentsOf: "~1".unicodeScalars)
                default: out.append(scalar)
                }
            }
        }
        return String(out)
    }

    func isStrictPrefix(of other: JSONPointer) -> Bool {
        tokens.count < other.tokens.count && Array(other.tokens.prefix(tokens.count)) == tokens
    }
}

public enum JSONPatchError: Error, Equatable {
    case invalidPointer(String)
    case invalidOperation(String)
    case pathNotFound(String)
    case invalidIndex(String)
    case testFailed(String)
    case moveIntoOwnChild(String)
}

/// Une opération JSON Patch (RFC 6902).
public enum JSONPatchOperation: Sendable, Equatable {
    case add(path: JSONPointer, value: JSONValue)
    case remove(path: JSONPointer)
    case replace(path: JSONPointer, value: JSONValue)
    case move(from: JSONPointer, path: JSONPointer)
    case copy(from: JSONPointer, path: JSONPointer)
    case test(path: JSONPointer, value: JSONValue)

    public var path: JSONPointer {
        switch self {
        case let .add(path, _), let .remove(path), let .replace(path, _),
             let .move(_, path), let .copy(_, path), let .test(path, _):
            return path
        }
    }

    public init(json: JSONValue) throws {
        guard let op = json["op"]?.stringValue, let pathText = json["path"]?.stringValue else {
            throw JSONPatchError.invalidOperation(json.serialized())
        }
        let path = try JSONPointer(pathText)
        func value() throws -> JSONValue {
            guard let v = json["value"] else { throw JSONPatchError.invalidOperation("\(op) sans value") }
            return v
        }
        func from() throws -> JSONPointer {
            guard let f = json["from"]?.stringValue else { throw JSONPatchError.invalidOperation("\(op) sans from") }
            return try JSONPointer(f)
        }
        switch op {
        case "add": self = .add(path: path, value: try value())
        case "remove": self = .remove(path: path)
        case "replace": self = .replace(path: path, value: try value())
        case "move": self = .move(from: try from(), path: path)
        case "copy": self = .copy(from: try from(), path: path)
        case "test": self = .test(path: path, value: try value())
        default: throw JSONPatchError.invalidOperation(op)
        }
    }

    /// Décode un patch complet (tableau d'opérations).
    public static func list(from json: JSONValue) throws -> [JSONPatchOperation] {
        guard let items = json.arrayValue else {
            throw JSONPatchError.invalidOperation("un patch est un tableau")
        }
        return try items.map(JSONPatchOperation.init(json:))
    }
}

extension JSONValue {
    /// Applique un patch entier. Atomique : si une opération échoue, la valeur n'est pas modifiée.
    public mutating func apply(_ patch: [JSONPatchOperation]) throws {
        var copy = self
        for operation in patch {
            try copy.applyOne(operation)
        }
        self = copy
    }

    public func applying(_ patch: [JSONPatchOperation]) throws -> JSONValue {
        var copy = self
        try copy.apply(patch)
        return copy
    }

    /// Valeur désignée par un pointeur.
    public func value(at pointer: JSONPointer) throws -> JSONValue {
        var current = self
        for token in pointer.tokens {
            switch current {
            case let .object(o):
                guard let next = o[token] else { throw JSONPatchError.pathNotFound(pointer.description) }
                current = next
            case let .array(a):
                let index = try JSONValue.arrayIndex(token, count: a.count, allowEnd: false)
                current = a[index]
            default:
                throw JSONPatchError.pathNotFound(pointer.description)
            }
        }
        return current
    }

    private mutating func applyOne(_ operation: JSONPatchOperation) throws {
        switch operation {
        case let .add(path, value):
            try add(value, at: path.tokens[...], full: path)
        case let .remove(path):
            _ = try remove(at: path.tokens[...], full: path)
        case let .replace(path, value):
            _ = try self.value(at: path)
            if path.tokens.isEmpty {
                self = value
            } else {
                _ = try remove(at: path.tokens[...], full: path)
                try add(value, at: path.tokens[...], full: path)
            }
        case let .move(from, path):
            if from == path { _ = try value(at: from); return }
            guard !from.isStrictPrefix(of: path) else {
                throw JSONPatchError.moveIntoOwnChild(path.description)
            }
            let moved = try remove(at: from.tokens[...], full: from)
            try add(moved, at: path.tokens[...], full: path)
        case let .copy(from, path):
            let copied = try value(at: from)
            try add(copied, at: path.tokens[...], full: path)
        case let .test(path, expected):
            guard try value(at: path) == expected else {
                throw JSONPatchError.testFailed(path.description)
            }
        }
    }

    private mutating func add(_ value: JSONValue, at tokens: ArraySlice<String>, full: JSONPointer) throws {
        guard let token = tokens.first else {
            self = value
            return
        }
        let rest = tokens.dropFirst()
        switch self {
        case var .object(o):
            if rest.isEmpty {
                o[token] = value
            } else {
                guard var child = o[token] else { throw JSONPatchError.pathNotFound(full.description) }
                o[token] = nil
                try child.add(value, at: rest, full: full)
                o[token] = child
            }
            self = .object(o)
        case var .array(a):
            if rest.isEmpty {
                let index = try JSONValue.arrayIndex(token, count: a.count, allowEnd: true)
                a.insert(value, at: index)
            } else {
                let index = try JSONValue.arrayIndex(token, count: a.count, allowEnd: false)
                try a[index].add(value, at: rest, full: full)
            }
            self = .array(a)
        default:
            throw JSONPatchError.pathNotFound(full.description)
        }
    }

    private mutating func remove(at tokens: ArraySlice<String>, full: JSONPointer) throws -> JSONValue {
        guard let token = tokens.first else {
            // Retirer la racine : le document devient null.
            let old = self
            self = .null
            return old
        }
        let rest = tokens.dropFirst()
        switch self {
        case var .object(o):
            guard var child = o[token] else { throw JSONPatchError.pathNotFound(full.description) }
            let removed: JSONValue
            if rest.isEmpty {
                o[token] = nil
                removed = child
            } else {
                o[token] = nil
                removed = try child.remove(at: rest, full: full)
                o[token] = child
            }
            self = .object(o)
            return removed
        case var .array(a):
            let index = try JSONValue.arrayIndex(token, count: a.count, allowEnd: false)
            let removed: JSONValue
            if rest.isEmpty {
                removed = a.remove(at: index)
            } else {
                removed = try a[index].remove(at: rest, full: full)
            }
            self = .array(a)
            return removed
        default:
            throw JSONPatchError.pathNotFound(full.description)
        }
    }

    private static func arrayIndex(_ token: String, count: Int, allowEnd: Bool) throws -> Int {
        if token == "-" {
            guard allowEnd else { throw JSONPatchError.invalidIndex(token) }
            return count
        }
        guard !token.isEmpty,
              token.utf8.allSatisfy({ $0 >= 0x30 && $0 <= 0x39 }),
              token == "0" || !token.hasPrefix("0"),
              let index = Int(token),
              index < count || (allowEnd && index == count)
        else { throw JSONPatchError.invalidIndex(token) }
        return index
    }
}

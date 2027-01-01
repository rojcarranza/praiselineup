import Foundation

/// Writes down what the pretend server was asked and answered, for same_answers.py to ask the real server the same. One JSON object a line:
///
///   {"seed": [...], "people": {...}}  an order begins with these groups, each with the rows its leaders read, and these accounts
///   {"request": "GET me", ...}      a request it heard, also one whose answer the phone never got
///   {"change": "role", ...}         what somebody did who has no phone here
///   {"step": "A adds song"}         the step that made the lines above it
///   {"order": "3 of seed 1510"}     the order those lines were
@MainActor
package struct Record {
    let write: @MainActor (Data) -> Void

    package init(to file: FileHandle) { write = { file.write($0) } }

    func add(_ line: [String: Any]) {
        write(try! JSONSerialization.data(withJSONObject: line, options: [.fragmentsAllowed, .sortedKeys]) + Data("\n".utf8))
    }
}

extension Server {
    /// Nil while nothing is written down.
    package static var record: Record?

    package func made(step: String) { Self.record?.add(["step": step]) }
    package func ended(order: String) { Self.record?.add(["order": order]) }

    /// The groups as an order starts, before a phone asks anything.
    package func begin() {
        Self.record?.add([
            "seed": groups.indices.map { g in
                let group = groups[g]
                return [
                    "id": group.id, "name": group.name, "team": group.team, "code": group.code,
                    "members": group.members.map { ["name": $0.name, "role": $0.role] },
                    "rows": group.rows.map { ["kind": $0.kind.rawValue, "author": $0.author, "json": json($0, g, for: "dana")] as [String: Any] },
                ] as [String: Any]
            },
            "people": Self.people,
        ])
    }

    func note(_ change: String, _ person: String, in g: Int? = nil, role: String? = nil, with more: [String: Any] = [:]) {
        var line = more.merging(["change": change, "person": person]) { $1 }
        line["group"] = g.map { groups[$0].id }
        line["role"] = role
        Self.record?.add(line)
    }
}

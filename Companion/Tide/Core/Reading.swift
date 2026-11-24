struct Reading {
    let database: FolderDatabase
    var authorized = false

    func find(_ query: String, limit: Int) -> [FolderDatabase.Match] {
        guard authorized, (1...40).contains(limit) else { return [] }
        return Array(database.search(query, limit: limit).prefix(limit))
    }
}

extension Reading {
    func replace(_ version: String, with parts: [Passage]) throws {
        guard authorized else { throw CourseFailure("Reconnect folder") }
        _ = try database.add(version, title: "Reading") { insert in
            for part in parts { try insert(part) }
        }
    }
    mutating func unlink() throws {
        authorized = false
        try database.prune(keeping: [])
    }
}

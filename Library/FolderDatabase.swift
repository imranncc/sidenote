import Foundation
import SQLite3

/// A course owns one on-disk index per linked folder. The rest of the app only
/// holds filenames and timestamps in memory. PDF originals stay with Files.
struct LinkedFile: Codable, Sendable {
    let path: String
    let bytes: Int
    let modified: Date?
    let digest: String
    let pages: Int

    var inPlace: Bool { path.lowercased().hasSuffix(".pdf") }
    var version: String { CourseImport.key(Data((path + "\n" + digest).utf8)) }
}

final class FolderDatabase {
    private var db: OpaquePointer?
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    private var failure: CourseFailure {
        CourseFailure("The course search index could not be updated. " + String(cString: sqlite3_errmsg(db)))
    }
    init(_ url: URL, writing: Bool) throws {
        let mode = writing ? SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE : SQLITE_OPEN_READONLY
        guard sqlite3_open_v2(url.path, &db, mode | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
            if let db { sqlite3_close(db) }
            db = nil
            throw CourseFailure("The local course index is unavailable. Reconnect the folder.")
        }
        sqlite3_busy_timeout(db, 1000)
        if writing {
            try run("PRAGMA journal_mode=WAL")
            try run("CREATE TABLE IF NOT EXISTS refs (version TEXT, ordinal INTEGER, location TEXT, number INTEGER)")
            try run("CREATE UNIQUE INDEX IF NOT EXISTS refs_by_version ON refs(version, location)")
            try run("CREATE TABLE IF NOT EXISTS checked_files (path TEXT PRIMARY KEY, stamp TEXT, digest TEXT, pages INTEGER)")
            try run("CREATE VIRTUAL TABLE IF NOT EXISTS phrases USING fts5(title, body, tokenize='unicode61 remove_diacritics 2')")
        }
    }
    deinit { if let db { sqlite3_close(db) } }

    private func statement(_ sql: String, _ bindings: [String]) throws -> OpaquePointer {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db,sql,-1,&stmt,nil) == SQLITE_OK, let stmt else { throw failure }
        for (i,binding) in bindings.enumerated() {
            guard sqlite3_bind_text(stmt,Int32(i+1),binding,-1,transient) == SQLITE_OK else {
                sqlite3_finalize(stmt)
                throw failure
            }
        }
        return stmt
    }
    private func run(_ sql:String, _ bindings:[String] = []) throws {
        let stmt = try statement(sql,bindings)
        defer { sqlite3_finalize(stmt) }
        var state = sqlite3_step(stmt)
        while state == SQLITE_ROW { state = sqlite3_step(stmt) }
        guard state == SQLITE_DONE else { throw failure }
    }
    private func string(_ stmt:OpaquePointer,_ index:Int32)->String {
        guard let value=sqlite3_column_text(stmt,index) else{return ""}
        return String(cString:value)
    }
    private func delete(_ version:String) throws {
        try run("DELETE FROM phrases WHERE rowid IN (SELECT rowid FROM refs WHERE version = ?)",[version])
        try run("DELETE FROM refs WHERE version = ?",[version])
    }
    func contains(_ version:String) -> Bool {
        guard let s=try? statement("SELECT 1 FROM refs WHERE version = ? LIMIT 1",[version]) else {return false}
        defer {sqlite3_finalize(s)}
        return sqlite3_step(s)==SQLITE_ROW
    }
    /// This checkpoint is durable even if iPadOS suspends the app before the
    /// final course registry is written. Cache duplicate and prepared digests,
    /// too, so returning to the app never rereads unchanged file contents.
    private func stamp(_ date:Date,bytes:Int)->String {
        "\(bytes)-\(date.timeIntervalSinceReferenceDate.bitPattern)"
    }
    func cached(path:String,bytes:Int,modified:Date?)->(digest:String,pages:Int)? {
        guard let modified,let s=try? statement("SELECT digest,pages FROM checked_files WHERE path=? AND stamp=?",
                                               [path,stamp(modified,bytes:bytes)]) else{return nil}
        defer {sqlite3_finalize(s)}
        guard sqlite3_step(s)==SQLITE_ROW else{return nil}
        return (string(s,0),Int(sqlite3_column_int64(s,1)))
    }
    func remember(path:String,bytes:Int,modified:Date?,digest:String,pages:Int)throws {
        guard let modified else{return}
        try run("INSERT OR REPLACE INTO checked_files(path,stamp,digest,pages) VALUES (?,?,?,?)",
                [path,stamp(modified,bytes:bytes),digest,String(pages)])
    }
    func setTitle(_ title:String,version:String)throws {
        try run("UPDATE phrases SET title=? WHERE rowid IN (SELECT rowid FROM refs WHERE version=?)",[title,version])
    }
    /// Never expose an incomplete file. Older versions remain readable until
    /// the new manifest is saved, even if the user stops during an iCloud read.
    func add(_ version:String,title:String,produce:(_ insert:(Passage)throws->Void)throws->Void) throws -> Int {
        try run("BEGIN IMMEDIATE")
        do {
            try delete(version)
            var n=0
            try produce { passage in
                try Task.checkCancellation()
                n+=1
                try self.run("INSERT INTO refs(version, ordinal, location, number) VALUES (?, ?, ?, nullif(?,''))",
                             [version,String(n),passage.location,passage.number.map(String.init) ?? ""])
                try self.run("INSERT INTO phrases(rowid,title,body) VALUES (last_insert_rowid(),?,?)",
                             [title,passage.body.replacingOccurrences(of:"\0",with:" ")])
            }
            guard n>0 else {throw CourseFailure("No readable pages were found.")}
            try run("COMMIT")
            return n
        } catch {
            try? run("ROLLBACK")
            throw error
        }
    }
    func prune(keeping:Set<String>) throws {
        let s=try statement("SELECT DISTINCT version FROM refs",[])
        var stale=[String]()
        while sqlite3_step(s)==SQLITE_ROW {
            let id=string(s,0)
            if !keeping.contains(id) {stale.append(id)}
        }
        sqlite3_finalize(s)
        guard !stale.isEmpty else{return}
        try run("BEGIN IMMEDIATE")
        do {
            for id in stale {try delete(id)}
            try run("COMMIT")
        } catch {try? run("ROLLBACK");throw error}
    }
    struct Match {
        let version:String,part:Passage,snippet:String
    }
    private func rows(_ query:String,_ bindings:[String]) -> [Match] {
        guard let s=try? statement(query,bindings) else{return []}
        defer{sqlite3_finalize(s)}
        var values=[Match]()
        while sqlite3_step(s)==SQLITE_ROW {
            let section=string(s,1), body=string(s,3)
            let part=Passage(number:Int(string(s,2)),location:section,body:body)
            let snippet=sqlite3_column_count(s)>4 ? string(s,4):String(body.prefix(285))
            values.append(Match(version:string(s,0),part:part,snippet:snippet))
        }
        return values
    }
    func parts(_ version:String,location:String?=nil)->[Match] {
        var sql="SELECT r.version,r.location,r.number,p.body FROM refs AS r JOIN phrases AS p ON p.rowid=r.rowid WHERE r.version=?"
        var args=[version]
        if let location { sql+=" AND r.location=?";args.append(location) }
        return rows(sql+" ORDER BY r.ordinal",args)
    }
    func search(_ input:String,limit:Int)->[Match] {
        let ignore:Set<String>=["it","of","is","to","in","we","at","on","by","many","how","why","where","which","what","when","can","the","are","and","for","this","about","with","our","from","into","please","explain","help","that","show","does","would","could","you","give","tell","work","step","was","have","has","its","should","here","need","using","student"]
        let tokens=input.lowercased().prefix(480).split(whereSeparator:{!$0.isLetter && !$0.isNumber}).map(String.init)
        let terms=tokens.filter{($0.count>1 || $0.first?.isNumber==true) && !ignore.contains($0)}.prefix(12)
        guard !terms.isEmpty else{return []}
        let expression=terms.map { term in
            // The prefix "exam*" also matches every worked example.
            if ["exam","exams","examination","examinations"].contains(term) {
                return "(exam OR exams OR examination OR examinations)"
            }
            return "\"" + term + "\"" + (term.count>=4 ? "*":"")
        }.joined(separator:" OR ")
        return rows("""
            SELECT r.version,r.location,r.number,phrases.body,snippet(phrases,1,'','',' … ',38)
            FROM phrases JOIN refs r ON r.rowid=phrases.rowid
            WHERE phrases MATCH ? ORDER BY bm25(phrases,2.5,1.0) LIMIT ?
            """,[expression,String(min(400,max(40,limit*5)))])
    }
}

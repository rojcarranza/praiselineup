import Foundation

@testable import PraiseLineup

/// A group's date in the shape the live server sends it, on `/changes` and on the group's date list.
func serverDate(
    _ id: String, team: String, at date: Date, parts: [(user: String, part: String)] = [], songs: [String] = [], kind: String = "service", place: String = "",
    published: Bool = true, deleted: Bool = false
) -> String {
    let stamp = { (at: Date) in ISO8601DateFormatter().string(from: at) }
    let roles = parts.map { #"{"userID":"\#($0.user)","roleName":"\#($0.part)"}"# }.joined(separator: ",")
    // A setlist row's own id is made of its place on the list and the date's last 12 digits, so dates in one test need different last digits.
    let rows = songs.enumerated().map { place, song in
        #"{"notes":"","tempo":80,"songID":"\#(song)","id":"9\#(place)3C3D93-A2A2-43B3-A868-\#(id.suffix(12))","links":[],"key":"D","arrangement":[],"position":\#(place),"timeSignature":"4\/4"}"#
    }.joined(separator: ",")
    let marks = (published ? #""publishedAt":"2026-10-30T10:56:00Z","# : "") + (deleted ? #""deletedAt":"2026-10-30T11:00:00Z","# : "")
    return
        #"{"notes":"","updatedAt":"2026-10-30T10:55:56Z","roles":[\#(roles)],"teamID":"\#(team)","id":"\#(id)","title":"","serviceAt":"\#(stamp(date))","scriptNote":"","kind":"\#(kind)","place":"\#(place)","sets":[],\#(marks)"songs":[\#(rows)]}"#
}

/// The same date as the app reads it from an answer.
func readDate(_ json: String) -> DateDTO {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return try! decoder.decode(DateDTO.self, from: Data(json.utf8))
}

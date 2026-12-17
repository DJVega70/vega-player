import Foundation
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class Library: ObservableObject {
    @Published private(set) var tracks: [Track] = []
    @Published private(set) var albums: [Album] = []
    @Published private(set) var artists: [String] = []
    @Published private(set) var scanning = false
    @Published private(set) var importing = false

    let root: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private var known: [String: Track] = [:]
    private var scanAgain = false

    static var importTypes: [UTType] {
        var t: [UTType] = [.audio, .folder, .mp3, .wav, .aiff, .mpeg4Audio]
        if let flac = UTType(filenameExtension: "flac") { t.append(flac) }
        return t
    }

    init() {
        Task { await scan() }
    }

    /// Finds new or changed files in Documents and reads their tags. Unchanged files are reused.
    func scan() async {
        if scanning { scanAgain = true; return }
        scanning = true
        let root = self.root
        let previous = known
        let result: [String: Track] = await Task.detached(priority: .userInitiated) {
            var out: [String: Track] = [:]
            for (url, date) in Scanner.audioFiles(in: root) {
                let id = Scanner.relative(url, root: root)
                if let old = previous[id], old.modified == date {
                    out[id] = old
                } else if let t = await Scanner.read(url, root: root, modified: date) {
                    out[id] = t
                }
            }
            return out
        }.value
        known = result
        rebuild()
        scanning = false
        if scanAgain { scanAgain = false; await scan() }
    }

    private func rebuild() {
        let sorted = known.values.sorted { a, b in
            let ka = a.shownArtist.localizedLowercase, kb = b.shownArtist.localizedLowercase
            if ka != kb { return ka < kb }
            if a.album != b.album { return a.album.localizedLowercase < b.album.localizedLowercase }
            if a.discNo != b.discNo { return a.discNo < b.discNo }
            if a.trackNo != b.trackNo { return a.trackNo < b.trackNo }
            return a.title.localizedLowercase < b.title.localizedLowercase
        }
        tracks = sorted
        var groups: [String: [Track]] = [:]
        var order: [String] = []
        for t in sorted {
            if groups[t.albumKey] == nil { order.append(t.albumKey) }
            groups[t.albumKey, default: []].append(t)
        }
        albums = order.compactMap { k in
            guard let ts = groups[k], let first = ts.first else { return nil }
            return Album(id: k, title: first.album, artist: first.shownArtist, tracks: ts)
        }.sorted { $0.title.localizedLowercase < $1.title.localizedLowercase }
        artists = Array(Set(sorted.map(\.shownArtist))).sorted { $0.localizedLowercase < $1.localizedLowercase }
    }

    func albums(by artist: String) -> [Album] { albums.filter { $0.artist == artist } }

    /// Copies picked files or folders into Vega's own storage.
    func importFiles(_ urls: [URL]) async {
        importing = true
        let root = self.root
        await Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            for u in urls {
                let ok = u.startAccessingSecurityScopedResource()
                defer { if ok { u.stopAccessingSecurityScopedResource() } }
                let base = u.deletingPathExtension().lastPathComponent, ext = u.pathExtension
                var dest = root.appendingPathComponent(u.lastPathComponent)
                var n = 2
                while fm.fileExists(atPath: dest.path) {
                    dest = root.appendingPathComponent(ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)")
                    n += 1
                }
                try? fm.copyItem(at: u, to: dest)
            }
        }.value
        importing = false
        await scan()
    }

    func delete(_ track: Track) {
        try? FileManager.default.removeItem(at: track.url)
        known[track.id] = nil
        rebuild()
    }
}

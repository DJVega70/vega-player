import Foundation
import AVFoundation
import AudioToolbox
import ImageIO
import UIKit

struct Track: Identifiable, Hashable {
    let id: String          // path relative to Documents
    let url: URL
    var title: String
    var artist: String
    var album: String
    var albumArtist: String
    var trackNo: Int
    var discNo: Int
    var duration: Double
    var sampleRate: Double
    var bitDepth: Int
    var format: String
    var modified: Date

    var albumKey: String { (albumArtist.isEmpty ? artist : albumArtist) + "\u{1}" + album }
    var shownArtist: String { albumArtist.isEmpty ? artist : albumArtist }
    var isHiRes: Bool { bitDepth > 16 || sampleRate > 48_000 }

    var khz: String {
        let k = sampleRate / 1000
        return k.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(k)) : String(format: "%.1f", k)
    }
    /// "24/96", or "320 kHz"-style fallback for lossy files.
    var quality: String { bitDepth > 0 ? "\(bitDepth)/\(khz)" : "\(khz) kHz" }
    var qualityLong: String {
        bitDepth > 0 ? "\(format) · \(bitDepth)-bit / \(khz) kHz" : "\(format) · \(khz) kHz"
    }
}

struct Album: Identifiable, Hashable {
    let id: String
    let title: String
    let artist: String
    let tracks: [Track]
    var cover: Track { tracks[0] }
    var year: String { "" }
    var summary: String {
        let best = tracks.max { ($0.bitDepth, $0.sampleRate) < ($1.bitDepth, $1.sampleRate) } ?? tracks[0]
        return "\(best.qualityLong) · \(tracks.count) \(tracks.count == 1 ? "track" : "tracks")"
    }
}

/// File discovery and tag reading. Nothing here touches the main actor.
enum Scanner {
    static let exts: Set<String> = ["flac", "m4a", "alac", "wav", "aif", "aiff", "aifc", "mp3", "aac", "caf"]

    static func audioFiles(in root: URL) -> [(URL, Date)] {
        var out: [(URL, Date)] = []
        let keys: [URLResourceKey] = [.isRegularFileKey, .contentModificationDateKey]
        guard let en = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else { return out }
        while let obj = en.nextObject() {
            guard let u = obj as? URL, exts.contains(u.pathExtension.lowercased()) else { continue }
            let v = try? u.resourceValues(forKeys: Set(keys))
            guard v?.isRegularFile ?? true else { continue }
            out.append((u, v?.contentModificationDate ?? .distantPast))
        }
        return out
    }

    static func relative(_ u: URL, root: URL) -> String {
        let p = u.standardizedFileURL.path, r = root.standardizedFileURL.path
        return p.hasPrefix(r) ? String(p.dropFirst(r.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/")) : u.lastPathComponent
    }

    static func read(_ url: URL, root: URL, modified: Date) async -> Track? {
        var t = Track(id: relative(url, root: root), url: url,
                      title: url.deletingPathExtension().lastPathComponent,
                      artist: "", album: "", albumArtist: "", trackNo: 0, discNo: 0,
                      duration: 0, sampleRate: 44_100, bitDepth: 0, format: url.pathExtension.uppercased(),
                      modified: modified)

        if url.pathExtension.lowercased() == "flac", let f = flacInfo(url) {
            t.format = "FLAC"
            if f.sampleRate > 0 { t.sampleRate = f.sampleRate }
            t.bitDepth = f.bits
            t.duration = f.duration
            apply(f.tags, to: &t)
        } else {
            readFormat(url, into: &t)
            await readTags(url, into: &t)
        }
        if t.artist.isEmpty { t.artist = "Unknown Artist" }
        if t.album.isEmpty { t.album = url.deletingLastPathComponent().lastPathComponent == "Documents" ? "Unknown Album" : url.deletingLastPathComponent().lastPathComponent }
        return t
    }

    // MARK: - Non-FLAC formats

    private static func readFormat(_ url: URL, into t: inout Track) {
        guard let f = try? AVAudioFile(forReading: url) else { return }
        let asbd = f.fileFormat.streamDescription.pointee
        if asbd.mSampleRate > 0 { t.sampleRate = asbd.mSampleRate; t.duration = Double(f.length) / asbd.mSampleRate }
        switch asbd.mFormatID {
        case kAudioFormatAppleLossless:
            t.format = "ALAC"
            t.bitDepth = losslessBits(asbd)
        case kAudioFormatFLAC:
            t.format = "FLAC"
            t.bitDepth = losslessBits(asbd)
        case kAudioFormatLinearPCM:
            let ext = url.pathExtension.lowercased()
            t.format = ext == "wav" ? "WAV" : (ext.hasPrefix("aif") ? "AIFF" : "PCM")
            t.bitDepth = Int(asbd.mBitsPerChannel)
        case kAudioFormatMPEGLayer3:
            t.format = "MP3"; t.bitDepth = 0
        case kAudioFormatMPEG4AAC, kAudioFormatMPEG4AAC_HE, kAudioFormatMPEG4AAC_HE_V2:
            t.format = "AAC"; t.bitDepth = 0
        default:
            t.bitDepth = Int(asbd.mBitsPerChannel)
        }
    }

    private static func losslessBits(_ asbd: AudioStreamBasicDescription) -> Int {
        if asbd.mBitsPerChannel > 0 { return Int(asbd.mBitsPerChannel) }
        switch asbd.mFormatFlags { case 1: return 16; case 2: return 20; case 3: return 24; case 4: return 32; default: return 0 }
    }

    private static func readTags(_ url: URL, into t: inout Track) async {
        let asset = AVURLAsset(url: url)
        guard let items = try? await asset.load(.metadata) else { return }
        for item in items {
            let key = item.commonKey
            let ident = item.identifier
            if key == .commonKeyTitle, let s = try? await item.load(.stringValue), !s.isEmpty { t.title = s }
            else if key == .commonKeyArtist, let s = try? await item.load(.stringValue), !s.isEmpty { t.artist = s }
            else if key == .commonKeyAlbumName, let s = try? await item.load(.stringValue), !s.isEmpty { t.album = s }
            else if ident == .iTunesMetadataAlbumArtist || ident == .id3MetadataBand {
                if let s = try? await item.load(.stringValue), !s.isEmpty { t.albumArtist = s }
            } else if ident == .iTunesMetadataTrackNumber {
                if let d = try? await item.load(.dataValue) { t.trackNo = pairNumber(d) }
            } else if ident == .iTunesMetadataDiscNumber {
                if let d = try? await item.load(.dataValue) { t.discNo = pairNumber(d) }
            } else if ident == .id3MetadataTrackNumber {
                if let s = try? await item.load(.stringValue) { t.trackNo = leadingInt(s) }
            } else if ident == .id3MetadataPartOfASet {
                if let s = try? await item.load(.stringValue) { t.discNo = leadingInt(s) }
            }
        }
    }

    private static func pairNumber(_ d: Data) -> Int {
        let b = [UInt8](d)
        guard b.count >= 4 else { return 0 }
        return Int(b[2]) << 8 | Int(b[3])
    }

    static func leadingInt(_ s: String) -> Int {
        Int(s.split(separator: "/").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? "") ?? 0
    }

    private static func apply(_ tags: [String: String], to t: inout Track) {
        if let v = tags["TITLE"], !v.isEmpty { t.title = v }
        if let v = tags["ARTIST"], !v.isEmpty { t.artist = v }
        if let v = tags["ALBUM"], !v.isEmpty { t.album = v }
        if let v = tags["ALBUMARTIST"] ?? tags["ALBUM ARTIST"], !v.isEmpty { t.albumArtist = v }
        if let v = tags["TRACKNUMBER"] { t.trackNo = leadingInt(v) }
        if let v = tags["DISCNUMBER"] { t.discNo = leadingInt(v) }
    }

    // MARK: - FLAC (STREAMINFO, Vorbis comments, embedded picture)

    struct FlacInfo {
        var sampleRate: Double = 0
        var bits = 0
        var duration: Double = 0
        var tags: [String: String] = [:]
        var picture: Data?
    }

    static func flacInfo(_ url: URL, wantPicture: Bool = false) -> FlacInfo? {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? fh.close() }
        guard let magic = try? fh.read(upToCount: 4), magic == Data("fLaC".utf8) else { return nil }
        var info = FlacInfo()
        var last = false
        while !last {
            guard let h = try? fh.read(upToCount: 4), h.count == 4 else { break }
            let hb = [UInt8](h)
            last = hb[0] & 0x80 != 0
            let type = hb[0] & 0x7F
            let len = Int(hb[1]) << 16 | Int(hb[2]) << 8 | Int(hb[3])
            let wanted = type == 0 || type == 4 || (type == 6 && wantPicture && info.picture == nil)
            if wanted {
                guard let b = try? fh.read(upToCount: len), b.count == len else { break }
                let d = [UInt8](b)
                switch type {
                case 0 where d.count >= 18:
                    let sr = Int(d[10]) << 12 | Int(d[11]) << 4 | Int(d[12]) >> 4
                    let bps = ((Int(d[12]) & 1) << 4 | Int(d[13]) >> 4) + 1
                    var total = UInt64(d[13] & 0x0F) << 32
                    total |= UInt64(d[14]) << 24 | UInt64(d[15]) << 16 | UInt64(d[16]) << 8 | UInt64(d[17])
                    info.sampleRate = Double(sr)
                    info.bits = bps
                    if sr > 0 { info.duration = Double(total) / Double(sr) }
                case 4:
                    info.tags = vorbisComments(d)
                case 6:
                    info.picture = pictureData(d)
                default: break
                }
            } else {
                guard let off = try? fh.offset() else { break }
                do { try fh.seek(toOffset: off + UInt64(len)) } catch { break }
            }
        }
        return info
    }

    private static func le32(_ d: [UInt8], _ i: Int) -> Int? {
        guard i + 4 <= d.count else { return nil }
        return Int(d[i]) | Int(d[i + 1]) << 8 | Int(d[i + 2]) << 16 | Int(d[i + 3]) << 24
    }
    private static func be32(_ d: [UInt8], _ i: Int) -> Int? {
        guard i + 4 <= d.count else { return nil }
        return Int(d[i]) << 24 | Int(d[i + 1]) << 16 | Int(d[i + 2]) << 8 | Int(d[i + 3])
    }

    private static func vorbisComments(_ d: [UInt8]) -> [String: String] {
        var tags: [String: String] = [:]
        guard let vlen = le32(d, 0) else { return tags }
        var i = 4 + vlen
        guard let count = le32(d, i) else { return tags }
        i += 4
        for _ in 0..<min(count, 4096) {
            guard let n = le32(d, i), n >= 0, i + 4 + n <= d.count else { break }
            let s = String(decoding: d[(i + 4)..<(i + 4 + n)], as: UTF8.self)
            if let eq = s.firstIndex(of: "=") {
                let k = s[..<eq].uppercased()
                if tags[k] == nil { tags[k] = String(s[s.index(after: eq)...]) }
            }
            i += 4 + n
        }
        return tags
    }

    private static func pictureData(_ d: [UInt8]) -> Data? {
        var i = 4
        guard let mimeLen = be32(d, i) else { return nil }
        i += 4 + mimeLen
        guard let descLen = be32(d, i) else { return nil }
        i += 4 + descLen + 16
        guard let dataLen = be32(d, i), i + 4 + dataLen <= d.count, dataLen > 0 else { return nil }
        return Data(d[(i + 4)..<(i + 4 + dataLen)])
    }

    // MARK: - Artwork

    static func artworkData(_ url: URL) async -> Data? {
        if url.pathExtension.lowercased() == "flac" {
            if let p = flacInfo(url, wantPicture: true)?.picture { return p }
        } else {
            let asset = AVURLAsset(url: url)
            if let items = try? await asset.load(.commonMetadata) {
                for item in items where item.commonKey == .commonKeyArtwork {
                    if let d = try? await item.load(.dataValue) { return d }
                }
            }
        }
        // Fall back to cover.jpg / folder.jpg beside the file.
        let dir = url.deletingLastPathComponent()
        for name in ["cover.jpg", "cover.png", "folder.jpg", "folder.png", "Cover.jpg", "Folder.jpg", "front.jpg"] {
            if let d = try? Data(contentsOf: dir.appendingPathComponent(name)) { return d }
        }
        return nil
    }

    static func downsample(_ data: Data, maxPixel: CGFloat) -> UIImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// Caches album art by album, at two sizes.
final class ArtCache: @unchecked Sendable {
    static let shared = ArtCache()
    private let cache = NSCache<NSString, UIImage>()
    private let missing = NSCache<NSString, NSNumber>()

    func image(for track: Track, maxPixel: CGFloat) async -> UIImage? {
        let key = "\(track.albumKey)#\(Int(maxPixel))" as NSString
        if let img = cache.object(forKey: key) { return img }
        if missing.object(forKey: key) != nil { return nil }
        let url = track.url
        let img = await Task.detached(priority: .utility) { () -> UIImage? in
            guard let d = await Scanner.artworkData(url) else { return nil }
            return Scanner.downsample(d, maxPixel: maxPixel)
        }.value
        if let img { cache.setObject(img, forKey: key) } else { missing.setObject(1, forKey: key) }
        return img
    }

    func clear() { cache.removeAllObjects(); missing.removeAllObjects() }
}

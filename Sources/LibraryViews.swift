import SwiftUI

struct RootView: View {
    @EnvironmentObject var lib: Library
    @EnvironmentObject var player: Player
    @Environment(\.scenePhase) private var phase
    @State private var section: Section = .albums
    @State private var showNow = false
    @State private var picking = false

    enum Section: String, CaseIterable { case albums = "Albums", artists = "Artists", songs = "Songs" }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Theme.bg.ignoresSafeArea()
                VStack(spacing: 0) {
                    header
                    if lib.tracks.isEmpty {
                        EmptyLibrary(picking: $picking)
                    } else {
                        sectionPicker
                        ScrollView {
                            Group {
                                switch section {
                                case .albums: AlbumGrid(albums: lib.albums)
                                case .artists: ArtistList()
                                case .songs: SongList()
                                }
                            }
                            .padding(.bottom, player.current == nil ? 24 : 110)
                        }
                        .scrollIndicators(.hidden)
                    }
                }
                if player.current != nil {
                    MiniPlayer { showNow = true }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 6)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Album.self) { AlbumView(album: $0) }
            .navigationDestination(for: ArtistRef.self) { ArtistView(name: $0.name) }
        }
        .fullScreenCover(isPresented: $showNow) { NowPlayingView() }
        .fileImporter(isPresented: $picking, allowedContentTypes: Library.importTypes, allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { Task { await lib.importFiles(urls) } }
        }
        .onChange(of: phase) { _, p in if p == .active { Task { await lib.scan() } } }
        .alert("Can’t play that", isPresented: Binding(get: { player.errorMessage != nil }, set: { if !$0 { player.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(player.errorMessage ?? "") }
        .animation(.easeOut(duration: 0.25), value: player.current?.id)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("VEGA").font(.serif(30, .medium)).tracking(6).foregroundStyle(Theme.goldGradient)
                Text("Hi-Res Audio Player").smallCaps()
            }
            Spacer()
            if lib.scanning || lib.importing {
                ProgressView().tint(Theme.gold).padding(.trailing, 6)
            }
            Button { picking = true } label: {
                Image(systemName: "plus").font(.system(size: 17, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .overlay(Circle().stroke(Theme.gold.opacity(0.5), lineWidth: 1))
            }
            .foregroundStyle(Theme.gold)
            .accessibilityLabel("Add music")
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    private var sectionPicker: some View {
        HStack(spacing: 26) {
            ForEach(Section.allCases, id: \.self) { s in
                Button { withAnimation(.easeOut(duration: 0.2)) { section = s } } label: {
                    VStack(spacing: 8) {
                        Text(s.rawValue).smallCaps(section == s ? Theme.ink : Theme.mute)
                        Rectangle().fill(section == s ? Theme.gold : .clear).frame(height: 1)
                    }
                    .fixedSize()
                }
            }
            Spacer()
            Text("\(lib.tracks.count) tracks").font(.system(size: 11).monospacedDigit()).foregroundStyle(Theme.mute)
        }
        .padding(.horizontal, 20)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
        .padding(.bottom, 14)
    }
}

struct ArtistRef: Hashable { let name: String }

// MARK: - Artwork

struct ArtView: View {
    let track: Track?
    var size: CGFloat
    var corner: CGFloat = 3
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                LinearGradient(colors: [Theme.panel2, Theme.panel], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "opticaldisc").font(.system(size: size * 0.3, weight: .ultraLight)).foregroundStyle(Theme.gold.opacity(0.5))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner))
        .overlay(RoundedRectangle(cornerRadius: corner).stroke(Theme.line, lineWidth: 1))
        .task(id: track?.albumKey) {
            image = nil
            guard let track else { return }
            image = await ArtCache.shared.image(for: track, maxPixel: max(200, size * 2.5))
        }
    }
}

// MARK: - Albums

struct AlbumGrid: View {
    let albums: [Album]
    private let cols = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        LazyVGrid(columns: cols, spacing: 22) {
            ForEach(albums) { a in
                NavigationLink(value: a) {
                    VStack(alignment: .leading, spacing: 6) {
                        GeometryReader { g in ArtView(track: a.cover, size: g.size.width) }
                            .aspectRatio(1, contentMode: .fit)
                            .shadow(color: .black.opacity(0.6), radius: 12, y: 8)
                        Text(a.title).font(.serif(15)).foregroundStyle(Theme.ink).lineLimit(1)
                        HStack(spacing: 6) {
                            Text(a.artist).font(.system(size: 12)).foregroundStyle(Theme.mute).lineLimit(1)
                            Spacer(minLength: 0)
                            if a.cover.isHiRes { Text("HI-RES").font(.system(size: 8, weight: .bold)).tracking(1).foregroundStyle(Theme.gold) }
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
    }
}

struct AlbumView: View {
    @EnvironmentObject var player: Player
    @EnvironmentObject var lib: Library
    @Environment(\.dismiss) private var dismiss
    let album: Album

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    ArtView(track: album.cover, size: 250, corner: 4)
                        .shadow(color: .black.opacity(0.7), radius: 30, y: 18)
                        .padding(.top, 8)
                    Text(album.title).font(.serif(26)).foregroundStyle(Theme.ink).multilineTextAlignment(.center)
                    Text(album.artist).font(.system(size: 15)).foregroundStyle(Theme.gold)
                    Text(album.summary).smallCaps()
                    HStack(spacing: 12) {
                        Button { player.play(album.tracks, startAt: 0) } label: {
                            Label("Play", systemImage: "play.fill").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GoldButton(filled: true))
                        Button {
                            if !player.shuffle { player.toggleShuffle() }
                            player.play(album.tracks, startAt: Int.random(in: 0..<album.tracks.count))
                        } label: {
                            Label("Shuffle", systemImage: "shuffle").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(GoldButton(filled: false))
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 6)

                    LazyVStack(spacing: 0) {
                        ForEach(Array(album.tracks.enumerated()), id: \.element.id) { i, t in
                            TrackRow(track: t, number: t.trackNo > 0 ? t.trackNo : i + 1, showArt: false) {
                                player.play(album.tracks, startAt: i)
                            }
                        }
                    }
                    .padding(.top, 10)
                }
                .padding(.bottom, player.current == nil ? 30 : 110)
            }
        }
        .navigationBarBackButtonHidden()
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(Theme.bg, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: { Image(systemName: "chevron.left").foregroundStyle(Theme.gold) }
            }
        }
    }
}

// MARK: - Artists

struct ArtistList: View {
    @EnvironmentObject var lib: Library
    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(lib.artists, id: \.self) { name in
                let albums = lib.albums(by: name)
                NavigationLink(value: ArtistRef(name: name)) {
                    HStack(spacing: 14) {
                        ArtView(track: albums.first?.cover, size: 52, corner: 26)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(name).font(.serif(17)).foregroundStyle(Theme.ink).lineLimit(1)
                            Text("\(albums.count) \(albums.count == 1 ? "album" : "albums")").font(.system(size: 12)).foregroundStyle(Theme.mute)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(Theme.mute)
                    }
                    .padding(.horizontal, 20).padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct ArtistView: View {
    @EnvironmentObject var lib: Library
    @EnvironmentObject var player: Player
    @Environment(\.dismiss) private var dismiss
    let name: String

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(name).font(.serif(32)).foregroundStyle(Theme.ink).padding(.horizontal, 20)
                    AlbumGrid(albums: lib.albums(by: name))
                }
                .padding(.bottom, player.current == nil ? 30 : 110)
            }
        }
        .navigationBarBackButtonHidden()
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(Theme.bg, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { dismiss() } label: { Image(systemName: "chevron.left").foregroundStyle(Theme.gold) }
            }
        }
    }
}

// MARK: - Songs

struct SongList: View {
    @EnvironmentObject var lib: Library
    @EnvironmentObject var player: Player
    @State private var query = ""

    var filtered: [Track] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return lib.tracks }
        return lib.tracks.filter { "\($0.title) \($0.artist) \($0.album)".lowercased().contains(q) }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.mute)
                TextField("Search songs, artists, albums", text: $query)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .foregroundStyle(Theme.ink)
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.mute) }
                }
            }
            .padding(.horizontal, 14).frame(height: 42)
            .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
            .padding(.horizontal, 20)
            .padding(.bottom, 4)

            let list = filtered
            LazyVStack(spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.element.id) { i, t in
                    TrackRow(track: t, number: nil, showArt: true) { player.play(list, startAt: i) }
                }
            }
        }
    }
}

struct TrackRow: View {
    @EnvironmentObject var player: Player
    @EnvironmentObject var lib: Library
    let track: Track
    let number: Int?
    let showArt: Bool
    let action: () -> Void
    @State private var confirmDelete = false

    var body: some View {
        let isCurrent = player.current?.id == track.id
        Button(action: action) {
            HStack(spacing: 14) {
                if showArt {
                    ArtView(track: track, size: 46, corner: 2)
                } else {
                    Group {
                        if isCurrent {
                            Image(systemName: player.isPlaying ? "waveform" : "pause.fill")
                                .symbolEffect(.variableColor.iterative, isActive: player.isPlaying)
                                .foregroundStyle(Theme.gold)
                        } else {
                            Text("\(number ?? 0)").font(.serif(15).italic()).foregroundStyle(Theme.mute)
                        }
                    }
                    .frame(width: 26)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(track.title).font(.system(size: 15, weight: .medium))
                        .foregroundStyle(isCurrent ? Theme.gold : Theme.ink).lineLimit(1)
                    Text(showArt ? "\(track.artist) · \(track.album)" : track.artist)
                        .font(.system(size: 12)).foregroundStyle(Theme.mute).lineLimit(1)
                }
                Spacer(minLength: 6)
                QualityBadge(track: track)
                Text(fmtTime(track.duration)).font(.system(size: 12).monospacedDigit()).foregroundStyle(Theme.mute)
            }
            .padding(.horizontal, 20).padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, showArt ? 80 : 60) }
        .contextMenu {
            Button(role: .destructive) { confirmDelete = true } label: { Label("Delete from this iPhone", systemImage: "trash") }
        }
        .confirmationDialog("Delete “\(track.title)” from this iPhone?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { lib.delete(track) }
        } message: { Text("This removes the music file from Vega. It can’t be undone.") }
    }
}

// MARK: - Empty state & buttons

struct EmptyLibrary: View {
    @Binding var picking: Bool
    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "hifispeaker.2").font(.system(size: 54, weight: .ultraLight)).foregroundStyle(Theme.goldGradient)
            Text("Your music lives here").font(.serif(26)).foregroundStyle(Theme.ink)
            Text("Add FLAC, ALAC, WAV, AIFF or MP3 files. Vega plays them at their original resolution through a USB DAC.")
                .font(.system(size: 14)).foregroundStyle(Theme.mute).multilineTextAlignment(.center).padding(.horizontal, 36)
            Button { picking = true } label: { Label("Add music from Files", systemImage: "plus") }
                .buttonStyle(GoldButton(filled: true)).padding(.top, 6)
            VStack(alignment: .leading, spacing: 8) {
                Text("Other ways to add music").smallCaps()
                Text("• From a Windows PC: in the Apple Devices app (or iTunes), open File Sharing, pick Vega Hi-Res and drag in your albums.")
                Text("• On the iPhone: in the Files app, copy music into On My iPhone › Vega Hi-Res.")
            }
            .font(.system(size: 13)).foregroundStyle(Theme.mute)
            .padding(16)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.line, lineWidth: 1))
            .padding(.horizontal, 24).padding(.top, 10)
            Spacer(); Spacer()
        }
    }
}

struct GoldButton: ButtonStyle {
    var filled: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .padding(.horizontal, 22).frame(height: 46)
            .foregroundStyle(filled ? Color.black : Theme.gold)
            .background {
                if filled { Capsule().fill(Theme.goldGradient) } else { Capsule().stroke(Theme.gold.opacity(0.6), lineWidth: 1) }
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

# Vega Player 2.0

A Spotify-style player for your Spotify library. It runs on your S26 Ultra (through your USB DAC)
and in Chrome or Edge on your Book 4 and X1 Pro.

**What's new in 2.0**
- **Playlists:** make new playlists, add songs, and remove songs (tap ⋮ on any song)
- **Queue:** add any song to Up next
- **Likes:** save or remove songs from Liked Songs (heart on the Now Playing screen, or ⋮)
- **Lyrics:** synced lyrics that scroll with the song. Tap a line to jump there. Lyrics come from LRCLIB, a free lyrics library.
- **Play on your computer:** on the Book 4 or X1 Pro, Vega Player now plays the music itself, in the browser.
  It shows up as "Vega Player (Windows)" in your device list, like the Spotify web player.
- **Volume slider** for devices that allow it
- **Wide-screen Now Playing:** album art on the left, lyrics on the right

## Upgrading from 1.0 (about 5 minutes)

1. **Upload the new files to GitHub.** On github.com, open your `vega-player` repository and click
   **Add file → Upload files**. Drag in `index.html`, `sw.js` and `README.md` from this folder, then click
   **Commit changes**. Give GitHub Pages a minute or two to update.
2. **Turn on the Web Playback SDK** (needed for playing on your computer). Go to
   developer.spotify.com/dashboard, open your Vega Player app, then **Settings → Edit**. Under
   "APIs used", tick **Web Playback SDK** next to Web API, and click **Save**.
3. **Reconnect once.** Open Vega Player. A **Reconnect** banner shows on Home. Tap it, then approve.
   Spotify asks again because 2.0 needs permission to edit playlists, save likes and play in the browser.
   Do this once on each device (phone, Book 4, X1 Pro).
4. On the phone, if the old version still shows, close the app fully and open it again.

Your Client ID and Redirect URI stay the same.

## Fresh setup (if starting from scratch)

1. **Put the app online.** Make a public GitHub repository named `vega-player`, upload every file in this
   folder, then go to **Settings → Pages**, pick branch `main` and `/ (root)`, and click Save. The app is
   then at `https://YOUR-GITHUB-NAME.github.io/vega-player/`.
2. **Register it with Spotify.** At developer.spotify.com/dashboard, click **Create app**. Set the
   Redirect URI to your GitHub Pages address (with the trailing slash). Tick **Web API** and **Web Playback SDK**,
   then save and copy the **Client ID**.
3. **Connect.** Open the address, paste the Client ID, tap **Connect Spotify**, and approve.
4. **Install it.** On the phone, use Chrome's ⋮ menu → **Add to Home screen → Install**. On Windows, use
   Chrome's or Edge's **Install app** icon in the address bar.

## Listening through your DAC (phone)
- In the Spotify app: Settings → Audio quality → set Streaming and Downloading to **Lossless**.
- Plug in the DAC, open Spotify once so the phone shows up as a device, then play from Vega.
- On the phone, the sound always comes from the Spotify app. Playing inside the browser only works on computers.
  That limit is Spotify's.

## Limits
- **Offline:** Spotify keeps downloaded music inside its own app, so Vega can't save songs. Turn on
  **Download** for a playlist or album in the Spotify app. For your own files offline, use Vega Hi-Res.
- Spotify's sound passes through the operating system's mixer, so it isn't bit-perfect.
- Spotify only lists the songs in playlists you own. Playlists you follow still play when you tap Play.
- Spotify needs Premium for its developer apps and allows 5 users per app, which is plenty for personal use.
- Some songs have no lyrics in LRCLIB yet. Vega says so when it can't find any.

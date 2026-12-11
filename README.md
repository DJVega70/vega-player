# Vega Player: setup (about 10 minutes, one time)

Vega Player is a Symfonium-style app for your Spotify library. It browses your
playlists, albums and Liked Songs, and it controls the Spotify app on your phone.
The sound comes from the Spotify app and goes out through your USB DAC.

You need: a Spotify Premium account and a free GitHub account.

## 1. Put the app online (GitHub Pages)
1. Sign in at github.com, then click **New repository**. Name it `vega-player`,
   make it **Public**, and click Create.
2. Click **uploading an existing file**. Drag in every file from this folder
   (index.html, manifest.json, sw.js, the three icon PNGs), then click **Commit changes**.
3. Go to **Settings → Pages**. Under Branch, pick `main` and `/ (root)`, then click Save.
4. After about a minute, the app is live at
   `https://YOUR-GITHUB-NAME.github.io/vega-player/`

## 2. Register it with Spotify
1. Go to developer.spotify.com/dashboard, sign in with your Premium account,
   and click **Create app**.
2. Name: Vega Player. Description: anything you like.
3. **Redirect URI**: enter your GitHub Pages address from step 1.4, with the trailing slash.
   The app also shows this address on its first screen, ready to copy.
4. Tick **Web API**, accept the terms, and click Save.
5. Copy the **Client ID**.

## 3. Install it on the S26 Ultra
1. Open your GitHub Pages address in **Chrome** on the phone.
2. Paste the Client ID and tap **Connect Spotify**, then approve.
3. In Chrome, open the ⋮ menu and tap **Add to Home screen → Install**.

## 4. Listening through the KA11
- In the Spotify app, go to Settings → Audio quality and set Streaming
  (and Downloading) to **Lossless**.
- Plug in the KA11 and the H200, open Spotify once so the phone shows up as a
  device, then play from Vega Player.
- If you tap Play and nothing happens, tap the speaker icon and pick your phone.

## Limits
- Spotify's sound always plays in the Spotify app and passes through Android's
  audio mixer, so it isn't bit-perfect. No third-party app can change that.
- Spotify only shows the song list for playlists you own. Playlists you follow
  still play when you tap **Play**.
- Spotify Development Mode apps allow 5 users, which is plenty for personal use.

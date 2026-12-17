# Vega Hi-Res for iPhone

A black-and-gold hi-res music player for iPhone, with analog VU meters. It plays FLAC, ALAC, WAV,
AIFF and MP3 files stored on the iPhone. Through a USB DAC it runs the output at each file's
own sample rate, and the **Native** light on the Now Playing screen shows when it does.

It is built on GitHub (on a Mac in the cloud) and installed from a Windows PC with **Sideloadly**,
using a free Apple ID.

## Install it from your Windows PC (about 15 minutes the first time)

**What you need:** the iPhone and its USB cable, a free Apple ID, and a Windows PC.

1. **Get the app file.** On github.com/DJVega70/vega-player, open **Releases** (right side) and download
   `VegaHiRes.ipa` from the newest "Vega Hi-Res for iPhone" release.
2. **Install Apple's drivers.** Install **iTunes** from apple.com/itunes (the download from Apple's website,
   not the Microsoft Store version), so Windows can talk to the iPhone.
3. **Install Sideloadly** from sideloadly.io.
4. **Connect the iPhone** with the cable, unlock it, and tap **Trust** on the iPhone.
5. **Open Sideloadly.** Drag `VegaHiRes.ipa` into it, check that the iPhone is selected, type an Apple ID
   email, and click **Start**. Enter that Apple ID's password when Sideloadly asks.
   *Tip:* make a separate free Apple ID just for this, rather than using the iPhone owner's main account.
6. **On the iPhone, allow the app:**
   - **Settings → Privacy & Security → Developer Mode** → turn on, and restart when it asks.
   - **Settings → General → VPN & Device Management** → tap the Apple ID you used → **Trust**.
7. Open **Vega Hi-Res**.

### Every 7 days
A free Apple ID only signs apps for 7 days. After that the app won't open until it's re-installed.
Plug the iPhone in and click **Start** in Sideloadly again (music and settings are kept). Sideloadly
can also refresh it automatically over Wi-Fi: tick **Automatic refresh** in its settings and leave it running.

## Adding music
- **From the PC:** open the **Apple Devices** app (or iTunes), select the iPhone, go to **Files**
  (File Sharing), choose **Vega Hi-Res**, and drag in album folders.
- **On the iPhone:** in the Files app, copy music into **On My iPhone → Vega Hi-Res**. Or tap **+**
  in Vega and pick files from iCloud Drive, OneDrive or anywhere the Files app can reach.

Album art comes from the file's embedded cover, or a `cover.jpg` / `folder.jpg` in the album folder.

## Using a USB DAC
- **iPhone 15 or newer (USB-C):** plug the DAC straight in.
- **iPhone 14 or older (Lightning):** use Apple's **Lightning to USB 3 Camera Adapter** (the one with a
  charging port) and plug a charger in for DACs that draw more power.
- On Now Playing, **Output** shows the DAC's name and the rate it's running at. A gold **Native** light means the
  DAC is running at the file's own sample rate. **Resampled** means iOS is converting it, which happens on the
  built-in speaker, with Bluetooth, and with DACs that don't support that rate.
- Turn the volume up on the iPhone; with most DACs that's the DAC's own volume.

## Notes
- iPhone can't play DSD (.dsf/.dff) or Ogg/Opus files.
- Bluetooth always resamples and compresses; use a wired DAC for hi-res.

## Building
Every push to this branch builds the app on GitHub Actions (`.github/workflows/build.yml`) and publishes
`VegaHiRes.ipa` as a release. The Xcode project is generated from `project.yml` with XcodeGen.

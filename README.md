<p align="center">
  <img src="Resources/Covey.png" width="128" alt="Covey icon">
</p>

<h1 align="center">Covey</h1>
<p align="center">Your music, in your MacBook's notch. Free, small and open source.</p>

<p align="center">
  <img src="docs/demo.gif" width="700" alt="Covey in the notch: a song playing, the player opening on hover, dragging the progress bar, a timer, battery alerts and the camera dot">
</p>

## What it does
- **Music**: the cover and moving bars sit beside the notch. Hover for the full player, with a progress bar you can drag.
- **Works with** Spotify, Apple Music, and YouTube or other audio from your browser.
- **Swipe to skip**: swipe two fingers sideways on the player.
- **Timer**: start one from the menu bar or by right-clicking the notch. It counts down next to your music and chimes when done.
- **Battery alerts**: charger in or out, 20% and 10% left, and Low Power Mode.
- **Camera and mic dot**: green or orange while any app is using them.
- **Screens without a notch**: the same things appear in a small pill at the top.

It hides behind the notch when there's nothing to show. Browser audio, battery alerts, the dot and the pill can each be turned off from the bird in the menu bar.

## Install
Download the `.dmg` from the [latest release](https://github.com/marcxxz21/covey/releases/latest), open it, and drag **Covey** onto **Applications**.

The first time you open it, macOS says it can't verify Covey, because it isn't registered with Apple. Click **Done**, then go to **System Settings > Privacy & Security** and click **Open Anyway**.

**Requirements:** a Mac with Apple silicon (M1 or later) and macOS 14 Sonoma or later.

To quit, click the bird in the menu bar and choose **Quit Covey**.

## Permissions
| Feature | Permission |
| --- | --- |
| Spotify and Apple Music | Automation. macOS asks the first time you play something. |
| Everything else | None |

If you clicked **Don't Allow**, turn it on in **System Settings > Privacy & Security > Automation**. macOS may ask again after an update.

## Good to know
- Browser audio relies on an unofficial route that a macOS update could close. Spotify and Apple Music don't depend on it.
- On a single YouTube video, previous and next may do nothing. That's up to the website.
- A timer is lost if you quit Covey. If the Mac is asleep when it ends, it rings on wake.

## Build from source
You need Apple's Command Line Tools (`xcode-select --install`), not the full Xcode.

```bash
./build.sh --run   # builds dist/Covey.app and opens it
```

`./make-dmg.sh` packs it into a `.dmg`. To see how the code fits together, read [How it works](docs/how-it-works.md).

## Credits
Inspired by [Cove](https://github.com/euraphhh/cove-macos) by Raphael Xavier. Swipe-to-skip, the draggable progress bar, the battery alerts and the camera detection are adapted from it (MIT, see [THIRD_PARTY_LICENSES.txt](THIRD_PARTY_LICENSES.txt)). The way browser audio is read comes from [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter).

The song and cover in the demo ("Chest Pain (I Love)" by Malcolm Todd) belong to their owners and are only there to show the app. They aren't covered by the license below.

## License
[MIT](LICENSE)

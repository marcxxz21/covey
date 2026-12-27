<p align="center">
  <img src="https://raw.githubusercontent.com/marcxxz21/covey/logo/logo.png" width="128" alt="Covey icon">
</p>

<h1 align="center">Covey</h1>
<p align="center">Your music, in your MacBook's notch. Free, small and open source.</p>

<p align="center">
  <img src="docs/demo.gif" width="700" alt="Covey in the notch: a song playing, the player opening on hover, dragging the progress bar, turning on shuffle, starring the song, switching the sound to AirPods, clicking the song to open its app, a custom timer in its own bubble, dragging a file to AirDrop or Hold, battery alerts, and whistling for the bird, which pops out and does a trick">
</p>

## What it does
- **Music**: the cover and moving bars sit beside the notch. Hover for the full player, with a progress bar you can drag.
- **Works with** Spotify, Apple Music, and YouTube, Netflix or anything else playing in your browser.
- **Shuffle and favorite**: turn shuffle on or off in Spotify and Apple Music, and star a song in Apple Music.
- **Where it plays**: a small icon shows if the sound comes from your AirPods, headphones, a monitor or the Mac itself. Click it to move the sound somewhere else.
- **Go to the app**: click the cover or title to open the app that's playing.
- **Swipe to skip**: swipe two fingers sideways on the player.
- **Timer**: pick a preset or type any time under **Custom…**, from the menu bar or by right-clicking the notch. It gets its own bubble next to your music and chimes when done.
- **AirDrop**: drag files or photos onto the notch and drop them on **AirDrop** to send them.
- **Hold files**: drop them on **Hold** instead and they wait there until you need them. Hover and click the small tray to see them, then drag them out again, one at a time or all together, as often as you like.
- **Battery alerts**: charger in or out, 20% and 10% left, and Low Power Mode.
- **Headphone alerts**: a quick checkmark when your AirPods or other headphones connect.
- **Updates**: when there's a new version, the bird drops out of the notch to tell you, and once more a week later if you missed it. Hover over it to get the download, then follow [these steps](#update).
- **Whistle for Covey**: call the bird from the menu bar. It peeks out, drops in and does a trick. Click it for another one.
- **Holidays**: the bird and the menu bar icon [dress up](#holidays) for special days, and the bird comes out to say hi.
- **Screens without a notch**: the same things appear in a small pill at the top.
- **Black or glass**: keep it black like the notch, or use Apple's Liquid Glass for the open player and the pill. On macOS 14 and 15 it's a simpler blur.
- **Pick your screen**: show Covey on all screens, or only the one you choose.

It hides behind the notch when there's nothing to show. To change how it looks, which screen it's on or how long files are held, click the bird in the menu bar and choose **Settings…**. You can also turn off browser audio, battery alerts, headphone alerts, holiday looks and the check for updates there, or have Covey open by itself when you log in.

## Holidays
The bird has an outfit for each of these, and the menu bar icon changes with it.

<p align="center">
  <img src="docs/holidays.gif" width="700" alt="Ten birds hanging from the notch, taking turns to look around: the usual one, and one dressed for New Year, Chinese New Year, Valentine's, Holy Week, Easter, Pride Month, UP graduation, Halloween and Christmas">
</p>

| Look | When |
| --- | --- |
| New Year | After Christmas week, to January 6 |
| Chinese New Year | From 12 days before, to the day after |
| Valentine's | February 8 to 20 |
| Holy Week | Palm Sunday to Easter, with its own bird on Easter Sunday |
| Pride Month | June |
| UP graduation | July 1 to August 15, 2027 |
| Halloween | October 15 to November 15 |
| Christmas | From December 1, through Christmas week |

The bird says hi once when a look begins, and once more on the day itself, like "Merry Christmas!" on December 25. It waits while you're in full screen or away. Your Mac works out the dates by itself, so nothing is looked up online. If you'd rather have the usual bird all year, turn off **Holiday looks** in **Settings…**.

The UP look is a personal tribute to the University of the Philippines class of 2027. It isn't official or connected to the university.

## Install
You need a Mac with Apple silicon (M1 or later) and macOS 14 Sonoma or later. It takes about two minutes.

### 1. Download and drag
Download `Covey-x.y.z.dmg` from the [latest release](https://github.com/marcxxz21/covey/releases/latest) and open it. Drag **Covey** onto **Applications**.

<p align="center">
  <img src="docs/install-1-drag.png" width="360" alt="The opened download, with Covey next to the Applications folder">
</p>

### 2. Open it, then click Done
Open Covey from your Applications folder. macOS will say it can't verify Covey. That's expected: Covey is free and isn't registered with Apple. Click **Done**, not **Move to Trash**.

<p align="center">
  <img src="docs/install-2-warning.png" width="253" alt="The macOS warning that Covey was not opened, with the Done button outlined">
</p>

### 3. Click Open Anyway
Open **System Settings > Privacy & Security** and scroll down to **Security**. Next to the message about Covey, click **Open Anyway** and confirm.

<p align="center">
  <img src="docs/install-3-open-anyway.png" width="460" alt="The Security section of System Settings, with an Open Anyway button for Covey">
</p>

### 4. Play something
A small bird appears in your menu bar. Play a song and Covey shows up beside the notch. If macOS asks to let Covey control Spotify or Music, click **Allow**.

**To quit,** click the bird in the menu bar and choose **Quit Covey**.

## Update
You don't need to uninstall anything, and your settings stay.

### 1. Click Get
When there's a new version, the bird comes out of the notch. Hover over it and click **Get**. You can also choose **Update Available** in its menu, or go to the [latest release](https://github.com/marcxxz21/covey/releases/latest).

<p align="center">
  <img src="docs/update-1-get.png" width="340" alt="The bird hanging from the notch, pointing at the new version and an outlined Get button">
</p>

Download `Covey-x.y.z.dmg` and open it.

### 2. Quit Covey
Click the bird in the menu bar and choose **Quit Covey**.

<p align="center">
  <img src="docs/update-2-quit.png" width="233" alt="The menu of the bird in the menu bar, with Quit Covey outlined">
</p>

### 3. Drag and replace
Drag **Covey** onto **Applications**, like the first time. When macOS says it's already there, choose **Replace**.

<p align="center">
  <img src="docs/update-3-replace.png" width="404" alt="macOS saying an older Covey already exists, with the Replace button outlined">
</p>

### 4. Open Covey again
If macOS says it can't verify it, [click Open Anyway](#3-click-open-anyway) like the first time.

The bird arrived in 0.1.15. On an older version, start from the latest release.

## Permissions
| Feature | Permission |
| --- | --- |
| Spotify and Apple Music | Automation. macOS asks the first time you play something. |
| Everything else | None |

If you clicked **Don't Allow**, turn it on in **System Settings > Privacy & Security > Automation**. macOS may ask again after an update.

## Good to know
- Browser audio relies on an unofficial route that a macOS update could close. Spotify and Apple Music don't depend on it.
- There's no favorite button for Spotify, because Spotify doesn't let other apps like a song without signing in. Click the song to open Spotify and like it there.
- The sound icon shows what your Mac is using. If you play Spotify on another device through Spotify Connect, it still shows the Mac's.
- What you see for a website is what it shares. Netflix gives only its name, so Covey shows "Netflix" and its icon instead of the film's title and picture.
- On a single YouTube video, previous and next may do nothing. That's up to the website.
- Files are held for 1 day unless you pick another time in **Settings**. To remove one yourself, point at it and click the ✕. The notch only points to your files: the originals are never moved or deleted, and dragging one out makes a copy. If you delete an original, it leaves the notch too.
- A picture dragged from Photos or a web page has no file yet, so Covey keeps its own copy and deletes it when the time is up.
- A timer is lost if you quit Covey. If the Mac is asleep when it ends, it rings on wake.

## Build from source
You need Apple's Command Line Tools (`xcode-select --install`), not the full Xcode.

```bash
./build.sh --run   # builds dist/Covey.app and opens it
```

`./make-dmg.sh` packs it into a `.dmg`. To see how the code fits together, read [How it works](docs/how-it-works.md).

## License
[MIT](LICENSE)

The song and cover in the demo ("Chest Pain (I Love)" by Malcolm Todd) belong to their owners and are only there to show the app. They aren't covered by this license.

<img src="Resources/Covey.png" width="128" alt="Covey icon">

# Covey

A small Dynamic Island for the MacBook notch: music first, plus a timer, battery alerts and a camera/mic dot. It works with Spotify, Apple Music, and audio from other apps such as YouTube in a browser.

- **Nothing playing:** it sits exactly behind the notch, so you don't see it.
- **Playing:** the notch widens a little, with the cover on one side and moving bars on the other.
- **Hover or click:** it opens into a player with the cover, title, artist, a progress bar you can drag, and previous / play-pause / next. Swiping sideways with two fingers skips tracks too.
- **Timer:** start one from the bird in the menu bar, or by right-clicking the notch. The countdown sits next to the notch; hover to add a minute, pause or cancel. It chimes when done.
- **Battery:** a short alert when you plug in or unplug, at 20% and 10%, and when Low Power Mode changes.
- **Camera/mic dot:** green while any app uses the camera, orange for the microphone only.
- **Other screens:** on a screen without a notch, the same things appear in a small pill at the top. It's gone when there's nothing to show.
- Move away and it closes. About 5 seconds after you pause, it hides again.

Browser audio, battery alerts, the dot and the pill each have an on/off switch in the bird menu. It needs macOS 14 or later.

## Install

For Macs with Apple silicon (M1 or later).

1. Download the `.dmg` from the [latest release](https://github.com/marcxxz21/covey/releases/latest) and open it.
2. Drag **Covey** onto **Applications**, then open it from there.
3. The first time, macOS says it can't verify Covey, because the app isn't registered with Apple (that takes a paid developer account). Click **Done**, go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway**.

Only do step 3 for a copy you got from this repo.

## Build and run

You need Apple's Command Line Tools (`xcode-select --install`). Full Xcode isn't needed.

```bash
./build.sh --run
```

This builds `dist/Covey.app` and opens it. Leave out `--run` to only build. `./make-dmg.sh` builds the app and packs it into a `.dmg`.

To try it without a music app, quit Covey and use the pretend player:

```bash
open dist/Covey.app --args --demo
```

## Allow it to control your music

The first time Spotify or Music plays, macOS asks if Covey may control that app. Click **Allow**. Covey only uses this to read the current song and to send play, pause, skip and seek.

If you said no, turn it on in **System Settings > Privacy & Security > Automation > Covey**. The bird icon in the menu bar has a shortcut to that page.

macOS may ask again after you rebuild. The app is signed locally ("ad-hoc"), so each build with changes looks like a new app to macOS.

## Quit

Click the bird icon in the menu bar and choose **Quit Covey**, or right-click the notch while it's showing a song. If the icon isn't visible, your menu bar is full and macOS has hidden it behind the notch; use the right-click.

Covey doesn't start at login.

## How it stays light

It waits for Spotify and Music to announce changes (and macOS, for browsers) to announce changes instead of checking all the time. It only re-reads the position (every 3 seconds) while the player is open. The moving bars are drawn by macOS itself and stop when the music stops.

Spotify covers are downloaded from the web address Spotify gives for the song. Nothing else uses the network.

## Good to know

- **Browser audio is unofficial.** Apple blocks normal apps from seeing what other apps are playing. Covey gets around this with a small helper that runs inside macOS's own `perl`, which is still allowed to look. It works on macOS 26.5, but any update could break it. Spotify and Apple Music don't depend on it.
- On a single YouTube video, previous and next may do nothing. That's up to the website.
- To turn browser audio off, click the bird in the menu bar and untick **Show Browser Audio**. The helper then stops completely.
- The timer, alerts and dot need no permission. The dot only knows that a camera or microphone is on, not what it records. macOS shows its own dot as well.
- A timer doesn't survive quitting Covey, and it can't ring while the Mac is asleep. It rings on wake instead.
- The pill is meant to stay out of full-screen apps, so it doesn't cover a film.
- If two apps are playing, Covey shows whichever changed last.

## Code

| File in `Sources/Covey` | What it does |
| --- | --- |
| `PlayerSource.swift` | The protocol every player follows. Add a new one here and list it in `main.swift`. |
| `ScriptedPlayer.swift` | Spotify and Apple Music, through AppleScript and their notifications |
| `SystemPlayer.swift` | Browsers and other apps, through the helper in `Helper/NowPlaying.m` |
| `DemoPlayer.swift` | The pretend player |
| `PlaybackModel.swift` | Picks the player to show |
| `CountdownTimer.swift`, `PowerMonitor.swift`, `PrivacyMonitor.swift` | The timer, battery alerts and camera/mic dot |
| `Hub.swift` | Decides what the island shows, and how big it is |
| `NotchController.swift` | One window per screen: finds the notch, resizes, handles the pointer |
| `Settings.swift` | The on/off switches |
| `NotchView.swift`, `EqualizerBars.swift` | What you see |

The icon is drawn by `scripts/make-icon.swift`.

## Credits

Swipe-to-skip, the draggable progress bar, the battery alerts and the camera detection are adapted from [Cove](https://github.com/euraphhh/cove-macos) by Raphael Xavier (MIT). Its license is in `THIRD_PARTY_LICENSES.txt`.

The idea of reading browser audio through `perl` comes from [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter). The helper here is written from scratch.

## License

MIT, see [LICENSE](LICENSE).

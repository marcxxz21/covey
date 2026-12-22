# How Covey works

## Staying light
Covey waits to be told about changes instead of checking for them. Spotify, Apple Music and macOS announce when playback, the battery, the camera or the microphone changes. It re-reads the song position every 3 seconds, and only while the player is open. macOS draws the moving bars itself, and they stop with the music.

Each window is exactly as big as what you see, so clicks beside the notch reach whatever is underneath.

## Browser audio
Apple blocks normal apps from asking what other apps are playing. The system's own `/usr/bin/perl` may still ask, so Covey runs a small helper library inside it and reads the answers. Turning **Browser Audio** off stops the helper completely.

## Privacy
The camera and mic dot only knows that a device is on, not what it records. The only thing Covey downloads is the cover image, from the web address Spotify gives for the song.

## The code
| File | What it does |
| --- | --- |
| `Sources/Covey/PlayerSource.swift` | The protocol every player follows. Add a new one here and list it in `main.swift`. |
| `ScriptedPlayer.swift` | Spotify and Apple Music, through AppleScript and their notifications |
| `SystemPlayer.swift`, `Helper/NowPlaying.m` | Browsers and other apps |
| `DemoPlayer.swift` | A pretend player, for trying the interface |
| `PlaybackModel.swift` | Picks the player to show |
| `CountdownTimer.swift`, `PowerMonitor.swift`, `PrivacyMonitor.swift` | Timer, battery alerts, camera and mic dot |
| `Hub.swift` | Decides what the island shows, and how big it is |
| `NotchController.swift` | One window per screen: finds the notch, resizes, handles the pointer |
| `NotchView.swift`, `EqualizerBars.swift` | What you see |
| `Settings.swift` | The on/off switches |
| `scripts/make-icon.swift` | Draws the app icon |

To try it without a music app, quit Covey and run:

```bash
open dist/Covey.app --args --demo
```

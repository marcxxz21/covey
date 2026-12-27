# How Covey works

## Staying light
Covey waits to be told about changes instead of checking for them. Spotify, Apple Music and macOS announce when playback, the battery or the sound output changes. While the player is open, it redraws the time once a second and re-reads the song position every 3 seconds. The moving bars are the one thing that costs something for as long as music plays: macOS draws them, and every redraw takes a little work. So they step together eight times a second instead of gliding, and stop with the music.

Each window is exactly as big as what you see, so clicks beside the notch reach whatever is underneath.

## Browser audio
Apple blocks normal apps from asking what other apps are playing. The system's own `/usr/bin/perl` may still ask, so Covey runs a small helper library inside it and reads the answers. Turning **Browser audio** off stops the helper completely.

## Privacy
Covey downloads three things: the cover image, from the web address Spotify gives for the song; Netflix's icon, from Apple's App Store, the first time you watch it; and once a day the number of the newest version, from GitHub. It adds nothing about you to these questions, though Apple and GitHub see your internet address, as any website does. The version check stops when you turn off **Check for updates**. Covey never installs anything by itself.

Files on the notch stay where they are; Covey remembers where to find them, plus a small thumbnail. Pictures that aren't files yet are saved in `~/Library/Application Support/Covey/Held Files` until their time is up. Nothing is uploaded. AirDrop is macOS's own: Covey hands it the files and you pick who gets them there. Pictures that aren't files yet are copied to a temporary folder for it, and deleted afterwards.

To open the notch as a file comes near, Covey is told by macOS when the mouse is pressed or dragged. It only checks whether a file is being dragged, and only next to the notch.

## The code
| File | What it does |
| --- | --- |
| `Sources/Covey/PlayerSource.swift` | The protocol every player follows. Add a new one here and list it in `main.swift`. |
| `ScriptedPlayer.swift` | Spotify and Apple Music, through AppleScript and their notifications |
| `SystemPlayer.swift`, `Helper/NowPlaying.m` | Browsers and other apps |
| `Netflix.swift` | Recognises Netflix by the tab's name, and gets its icon |
| `DemoPlayer.swift` | A pretend player, for trying the interface |
| `PlaybackModel.swift` | Picks the player to show |
| `CountdownTimer.swift`, `CustomTimer.swift` | Timer, and the window to type your own time |
| `FileShelf.swift`, `ShelfView.swift` | The held files: taking them in, letting them go, and the row you drag from |
| `AirDrop.swift` | Hands dropped files to macOS's AirDrop window |
| `AudioOutput.swift`, `OutputMenu.swift` | Where the sound plays, its icon, the menu to change it, and noticing new headphones |
| `PowerMonitor.swift` | Battery alerts |
| `Updates.swift` | Asks GitHub for the newest version once a day |
| `Bird.swift`, `BirdView.swift` | The bird. It comes out for a new version, to say hi when a holiday look begins and on the day itself, and when you whistle for it. Its poses are drawn beforehand, in `Resources/Bird.heic`, and in one more file for each holiday. |
| `Hub.swift` | Decides what the island shows, and how big it is |
| `NotchController.swift` | One window per screen: finds the notch, resizes, handles the pointer |
| `NotchView.swift`, `EqualizerBars.swift` | What you see |
| `Glass.swift` | The glass look |
| `SettingsWindow.swift`, `AppWindow.swift` | The settings, and the kind of window they and the custom timer use |
| `Settings.swift` | The on/off switches, and which screens to use |
| `Holiday.swift` | The menu bar icon, and the days it and the bird dress up for |
| `LoginItem.swift` | Open at login, which macOS keeps track of |
| `scripts/make-icon.swift` | Draws the app icon |

To try it without a music app, quit Covey and run:

```bash
open dist/Covey.app --args --demo
```

To see the bird, use `--pretend-update` the same way. It comes out after about five seconds.

To see a holiday look, use `--pretend-holiday=halloween`, or `newYear`, `chineseNewYear`, `valentines`, `holyWeek`, `pride`, `upGraduation` or `christmas`.

# MiniIsland

A small Dynamic Island for the Mac's notch, with a cat called Kevin living in it. Most of the time you don't see it: it only grows when there is something to tell you.

![Kevin the cat waving under the notch, blowing up a balloon and drinking coffee beside it](docs/kevin.png)

**Needs** a Mac with Apple silicon and macOS 14 or later. Made for the notch; on a Mac or a screen without one, it sits in the middle of the menu bar and stays invisible until something happens (rest the mouse at the very top of the screen to open it).

This is an early version, made for my own Mac. It hasn't been tried on many others yet.

## What it does

- **Music.** Spotify, Apple Music or both. The notch widens a little while a song plays; put the mouse on it for the controls.
- **Windows.** One click for each window of the app you're using.
- **Gestures.** Four fingers on the trackpad: up or down for the volume, left or right to skip, tap to pause.
- **Files.** Drag a file to the notch: left sends it by AirDrop, right keeps it on the shelf. New screenshots go there too.
- **Timer.** Right-click the notch, then 5 to 45 minutes or any other: `40`, `1h30`, `17:30`. It survives a restart, and Kevin tells you when it's over.
- **Meetings.** Kevin comes out 5 minutes before, with a Join button for Meet, Zoom, Teams and Webex.
- **Claude Code.** Kevin comes out when a session you aren't looking at finishes or needs you, and waits until you've seen it. If you turn it on, you can also Allow or Deny what Claude asks from there (sessions in the Claude app).
- **Desktop cards.** The weather where you are, and today's events plus your own tasks (⌃⌥T adds one). Five drawn themes, four styles: double-click a card to change it.
- **The eye in the menu bar** keeps the Mac on for a while, also with the lid closed (macOS asks for your password).

Every feature has a switch: right-click the notch → Settings.

![The notch while a song plays, and opened with the mouse on it](docs/music.png)

![Weather and to-do cards in the Steppe, Lyon and Gold themes](docs/cards.png)

## Install

1. Download [`MiniIsland.zip`](MiniIsland.zip), unzip it and move `MiniIsland.app` to Applications.
2. The app isn't signed by a registered Apple developer, so macOS blocks it the first time. Once, in Terminal:
   `xattr -dr com.apple.quarantine /Applications/MiniIsland.app`
3. Open it. Kevin shows you around and asks for each permission where it is needed.

That command tells macOS to trust the download. If you'd rather not, read the code and build it yourself (below).

Remove it: quit it from the right-click menu and move the app to the Trash. If you connected Claude Code, press Disconnect in Settings first.

## What it reads and sends

Everything stays on your Mac, with three exceptions: your position, rounded to about 1 km, goes to Open-Meteo for the weather card (and to Apple, for the name of the place); song covers come from Spotify; once a day it looks on GitHub for a new version. The weather card and the update check can be turned off.

- **Accessibility** is for listing and switching windows, and for hearing the Claude app's notifications.
- **Claude Code:** Connect adds hooks to `~/.claude/settings.json`, and keeps a copy of the file from before. MiniIsland also reads the Claude app's session list and log on your Mac, to know which session is on screen.
- **Lid closed:** a small script runs as administrator until the time is up, then puts sleep back. MiniIsland never sees your password.

The four-finger gestures use a private macOS framework, so a macOS update can break them.

## Build

`./build.sh` (Command Line Tools are enough) makes `build/MiniIsland.app`. No Xcode, no dependencies.

## Credits

Weather data by [Open-Meteo.com](https://open-meteo.com/), under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).

MiniIsland is a personal project. It isn't made or endorsed by Apple, Spotify or Anthropic.

## Licence

The code is under the [MIT licence](LICENSE).

**Kevin isn't.** His name, his look and his drawings (in `Sources/Critter.swift`, `Acts.swift` and `Sides.swift`, and in `docs/kevin.png`) are © 2026 Iacopo Bellavite, all rights reserved. You can build MiniIsland and share it with him in it; please don't use him anywhere else.

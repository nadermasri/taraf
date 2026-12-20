<div align="center">

<img src="docs/images/icon.png" width="128" alt="Taraf icon">

# Taraf

**Your MacBook notch, but useful.**

Move your mouse up to the notch and it opens into a small panel with your music, calendar, to-dos, clipboard and files.

*Taraf (طرف) means "edge" in Arabic.*

[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?logo=apple)](#install)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-8b5cf6)](LICENSE)
[![Latest release](https://img.shields.io/github/v/release/nadermasri/taraf?color=ec4899)](https://github.com/nadermasri/taraf/releases/latest)

<img src="docs/images/home.png" width="860" alt="Taraf open, showing the song playing and the clock">

</div>

## Features

### 🎵 Now Playing, from any app
Anghami, Spotify, Apple Music, YouTube in a browser and most other players. Album art, a progress bar you can drag to jump anywhere in the song, and play / pause / skip. The panel's accent colour matches the album cover.

While music plays, the closed notch shows the cover and moving equalizer bars:

<img src="docs/images/closed-music.png" width="560" alt="Closed notch with album art and equalizer bars">

### 📅 Today: calendar and to-dos
Your next meetings from Google Calendar, Outlook, iCloud or any calendar link, with a **Join** button for Zoom, Meet, Teams and Webex links. Next to it is your to-do list, synced with Apple Reminders, so anything you add in the notch shows up on your iPhone and the other way round. Ten minutes before a meeting, the notch starts counting down.

<img src="docs/images/today.png" width="860" alt="Today tab with events and to-dos">

### 📋 Clipboard history
The last 30 things you copied. Click one to copy it again. Passwords are never recorded: anything copied in the Passwords app, Keychain Access or a password manager like 1Password or Bitwarden (including their menu bar pop-ups) is skipped. Right-click an item to stop recording any other app. Nothing is saved to disk.

<img src="docs/images/clipboard.png" width="860" alt="Clipboard tab">

### 🗒️ Sticky notes *(optional)*
Coloured notes you type straight into. Click **New note**, write, and it stays there between restarts. Hover a note to change its colour or delete it.

<img src="docs/images/notes.png" width="860" alt="Sticky notes tab">

### ⌘ Keyboard shortcuts *(optional)*
Over 100 Mac shortcuts in seven groups: essentials, screenshots, text, windows, Finder, browser and system. Search by what you want to do ("screenshot", "hidden files") or by the keys ("cmd shift 4"). Add **your own shortcuts** too: press the keys to record them, or import the custom app shortcuts you made in System Settings. They show up first, under My Shortcuts.

<img src="docs/images/shortcuts.png" width="860" alt="Keyboard shortcuts tab">

Turn both on in **Settings → Tabs**.

### ✨ Pop-ups from the notch

| Volume & brightness | Charging | Headphones |
|:---:|:---:|:---:|
| <img src="docs/images/volume.png" width="280" alt="Volume HUD"> | <img src="docs/images/charging.png" width="280" alt="Charging"> | <img src="docs/images/airpods.png" width="280" alt="AirPods connected"> |
| Replaces the macOS pop-up (optional) | Plugged in, unplugged, low battery | AirPods & Beats with battery levels |

**Unlock wink**: a little face waits under the notch on the lock screen, then winks and turns into a check the moment you unlock. Right after you log in, it says "Welcome back".

### And more
- **Shelf**: drop files on the notch to keep them handy, drag them back out, or AirDrop them.
- **Mirror**: a quick camera check before calls. The camera only runs while the tab is open.
- **Swipe** sideways with two fingers on the open notch to switch tabs.
- **Any calendar**: connect Google, Outlook or iCloud in **Settings → Calendar**, choose which calendars appear, or paste any iCal link (school, sports, holidays, a shared work calendar). Cancelled and declined meetings are hidden, and you can right-click any event to hide it or its whole series.
- **Your tab order**: drag tabs into the order you like in **Settings → Tabs**.
- **Settings**: accent colour, hover delay, which tabs to show, and every pop-up can be switched off, all organised into sections in a sidebar.
- **Updates itself** when a new version is released.
- Works on Macs **without a notch** too: Taraf draws a small one in the menu bar.

## Install

### Homebrew

```bash
brew install --cask nadermasri/taraf/taraf
```

### Or download

1. Download **Taraf-x.y.z.zip** from the [latest release](https://github.com/nadermasri/taraf/releases/latest).
2. Unzip it and drag **Taraf** into your **Applications** folder.
3. Open it (see the next section the first time).

### First launch

Taraf is free and open source and isn't yet notarized by Apple, so the first time you open it, macOS shows **"Apple could not verify Taraf…"**. To open it:

1. Click **Done** on that message.
2. Open **System Settings → Privacy & Security**.
3. Scroll down to Security and click **Open Anyway** next to Taraf, then confirm.

You only do this once. Updates install from inside the app and open normally.

<details>
<summary>Prefer the Terminal?</summary>

```bash
xattr -dr com.apple.quarantine /Applications/Taraf.app
```

</details>

### Permissions

A short welcome guide walks you through these on first launch. All are optional, and macOS remembers them across updates.

| Permission | Used for | Asked when |
|---|---|---|
| Calendar | Showing your events and the meeting countdown | You click **Show my calendar** |
| Reminders | Syncing your to-dos with the Reminders app | You click **Sync with Reminders** |
| Camera | The Mirror tab | You open the Mirror tab |
| Bluetooth | Noticing when headphones connect | Taraf first starts |
| Accessibility | Taking over the volume & brightness keys | You turn on the volume & brightness pop-up |

## Using Taraf

- **Open it**: move the mouse to the top of the screen, onto the notch.
- **Switch tabs**: click the icons on the left, or swipe sideways with two fingers.
- **Keep a file**: drag it onto the notch, and it lands on the Shelf.
- **Add a to-do**: type in the Today tab and press Return. Click anywhere else, or press Esc, to close. Pick which Reminders list to use in Settings → To-dos.
- **Jump in a song**: drag along the progress bar. This works with players that allow it, like Apple Music, Spotify and YouTube; Anghami doesn't let other apps jump within a song yet.
- **Settings**: the gear in the open notch, or the ✦ icon in the menu bar → Settings… (⌘,).

## Privacy

Taraf runs entirely on your Mac. No accounts, no analytics. The only network requests are:
- looking up missing album covers and song lengths in the public iTunes catalogue (song title and artist only; you can turn this off in Settings), and
- checking GitHub for updates.

Clipboard history is kept in memory only, and anything a password manager marks as secret is ignored.

## Build from source

Requires macOS 14+ and the Xcode command line tools.

```bash
git clone https://github.com/nadermasri/taraf.git
cd taraf
./build.sh --run
```

The app is written to `build/Taraf.app`. Other useful commands:

| Command | What it does |
|---|---|
| `./build.sh --run` | Build and launch |
| `./release.sh` | Build the release zip, update feed (`appcast.xml`) and Homebrew cask |
| `swift Tools/make_icon.swift .` | Redraw the app icon |
| `build/Taraf.app/Contents/MacOS/Taraf --render-previews docs/images` | Re-render the screenshots in this README |

## Acknowledgements

Taraf uses [Sparkle](https://sparkle-project.org) for updates (MIT license). See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## License

Taraf is free software, released under the [GNU General Public License v3.0](LICENSE). You're free to use, study, change and share it. If you share a changed version, it has to stay open source under the same license.

Made with care by **Nader Al Masri** · [github.com/nadermasri](https://github.com/nadermasri)

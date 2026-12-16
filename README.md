# Cyclop

*English · [Русский](README.ru.md)*

This is a customised fork of [Cyclop](https://github.com/akalikbergenov/cyclop).
The `feature/wispr-screenshots` branch adds Wispr Flow history, a screenshot
gallery, online translation and an adjustable panel close delay.

The MacBook notch as a working tool. A native SwiftUI/AppKit app: invisible at
rest, and on hover it unfolds downwards into a panel with a player, a shelf for
files, clipboard history and your next meetings.

![The original Cyclop panel](docs/panel.png)

The screenshot shows the original interface; this fork has additional tabs and
settings. To get this version, [build our branch](#building). The original
project's releases may not contain these changes.

The track in the screenshot is playing in a browser tab — Cyclop reads it from
macOS itself, with no permissions and nothing to configure in the browser. How
that works is below.

## What it does

| Tab | What it does |
|---|---|
| **Music** | Artwork, track, artist, a scrubber that seeks, prev / play-pause / next. The source is **anything**: a player, a browser tab, any app macOS itself can see |
| **Shelf** | Drag files into the notch and they stay there until needed; drag a card out and the file goes wherever it is dropped. A click selects a card, ⌘-click selects several, and then the whole group is dragged. A screenshot taken to the clipboard is saved as a file and lands here too — including one taken on an iPhone, if you copy it there |
| **Clipboard** | The last 40 copies; a click puts an entry back on the clipboard |
| **Wispr Flow** | The latest 30 unarchived dictations from Wispr Flow's local database. Click an entry to copy its text, or refresh the list |
| **Screenshots** | Up to 40 recent screenshots and screen recordings from a chosen folder: click to copy, double-click to open, drag to another app, or show in Finder |
| **Snippets** | A hand-kept list of what you are tired of retyping: an address, a phone number, an email. Added with a button in the panel, removed with the cross on a card; a click puts the text on the clipboard. The same list lives in `~/Library/Application Support/Cyclop/snippets.json` and can be edited there instead |
| **Calendar** | The next meeting a week ahead: how long until it starts and a button that joins the call — Zoom, Meet, Teams and others. The rest of the meetings as a list |
| **Translate** | Text is sent to Google Translate over the internet. Russian goes to English, other detected languages to Russian; choose languages or swap them manually. No macOS language packs are needed |
| **Currency** | An amount on one side, the other currency on the other; type into either. Daily rates are fetched over the network once an hour, and only while the tab is on |
| **Teleprompter** | A script that scrolls under the camera at a speed you set. The notch is the one place on the screen a teleprompter belongs: reading happens right beside the lens, so on the recording the eyes stay on the camera instead of travelling to a window below it. The panel holds itself open while the text is moving — reading a script means not touching the trackpad |
| **Notes** | Scratch, on the right rail of icons: jot something down, come back, delete it or carry it off through the clipboard. Hovering lands with the caret ready; blank notes sweep themselves out |

The panel opens when the pointer reaches the notch and collapses after it leaves.
Opening and closing delays can be adjusted independently in Settings.
The close delay defaults to 350 ms and can be set from 50 ms to 2 seconds.
Tabs switch on hover as well — but only if the pointer has come to rest on the
icon: one passing through switches nothing. During a file drag the panel opens by
itself and goes straight to the shelf. The menu bar icon toggles the panel,
hides every tab's contents at once, and quits. The icon itself can be
removed — ⌘-drag it off the bar, or flip the switch in Settings — and
relaunching Cyclop brings it back.

Any tab can be switched off in **Settings → Show in Panel**. Off means two
things: the icon leaves the rail, and the tab's background work stops with
it — the clipboard poll, the calendar watch, the Now Playing helper, the
rate fetch. The rail is for what gets a glance between other things; a mode
used once a month may live there, but only as long as the people who never
use it can take it off.

## Requirements

- macOS 15 or newer
- Swift 6 toolchain (the full Xcode is not needed, Command Line Tools are enough)

The app works on Macs without a notch too: the panel then treats a 180 × 24 pt
area at the top centre of the screen as one.

## Building

```bash
git clone --branch feature/wispr-screenshots https://github.com/mikhailpopov6/cyclop.git
cd cyclop
./Scripts/bundle.sh          # swift build + assemble the .app + ad-hoc sign
open build/Cyclop.app
```

The icon is generated in code, with no graphics editor involved:

```bash
swift Scripts/make-icon.swift "$PWD/Resources/AppIcon.icns"
```

## Installation

After building, the app is at `build/Cyclop.app`. Run it there or quit the old
Cyclop and move the new app into Applications, replacing the previous copy. A
local build is ad-hoc signed and not notarised; macOS may require approval in
**System Settings → Privacy & Security** on first launch. Changing the app's
signature may also cause macOS to request permissions again.

The original project's release is not a substitute for this branch: it may not
include the features described here. To build a disk image locally, run
`./Scripts/dmg.sh`; the image is saved in `build/`.

## Permissions

**Nothing at launch, and nothing until you press the button that needs it.**
That is the promise, and it is narrower than "no permissions": Cyclop asks for
two, each one only when a tab that cannot work without it is used.

**Calendar**, for the Calendar tab. The system dialog appears neither at launch
nor when the tab is opened, but on an explicit press of a button on a screen
that explains why.

**Accessibility**, for the keyboard lock in Utilities. This one is heavier than
the first and deserves to be named plainly: it is the permission that lets an
app see and swallow every key press in the system, and nothing less can stop
keys from reaching macOS while you wipe them. Same terms — an explicit press
after an explanation — and switching the tab off in Settings means it is never
asked for.

For the screenshot gallery, select the folder in the system dialog. Reading
Wispr Flow history also depends on macOS access to that app's local database.

A file put on the shelf from Downloads, Documents or the Desktop can also cause
macOS to ask for access when the shelf is opened.
Refusing breaks nothing: the card stays, just without a preview.

The fallback path, if the main one ever stops working, would need more:
Automation for Apple Music and Spotify, and Accessibility for the media keys —
the same Accessibility as above.

## How it works

Why the window is shaped the way it is, why the pointer is polled on a
timer, why Now Playing lives inside `/usr/bin/perl`, what sitting idle
costs — eighteen notes on decisions the code does not show:
**[docs/architecture.md](docs/architecture.md)**.

## Limitations

- Now Playing rests on a private framework and on `/usr/bin/perl` remaining a
  platform binary without library validation. Apple can close this in any update
  — the Music and Spotify fallback takes over then. For the same reason the app
  is unfit for the App Store.
- Apple has deprecated the scripting runtimes (perl among them) and will remove
  them from the system one day. The helper survives exactly until that moment.
- The shelf references files rather than copying them: move the original and the
  card disappears on the next launch. The exception is clipboard screenshots,
  which are saved into `~/Pictures/Cyclop` and are never deleted automatically,
  even when the card leaves the shelf. Only the user clears that folder: the
  “Clear Screenshots Folder” in Settings sends its contents to the Trash —
  a hand too, not a schedule.
- Entries typed `org.nspasteboard.ConcealedType` (password managers) never enter
  the clipboard history.
- The join button appears only if the call link is in the event itself — in the
  location field, the notes or the URL. Meet, Zoom, Teams, Webex, Whereby, Jitsi,
  Telemost and Discord are recognised.
- A screenshot from the iPhone arrives through Universal Clipboard, so it needs
  what that needs: one Apple ID, Bluetooth and Wi-Fi on, Handoff enabled and the
  devices near each other. And it overwrites the clipboard on the Mac — what was
  overwritten stays in the Clipboard tab one click away.
- Translation requires internet access and sends the entered text to Google.
  The unofficial service interface may change or become unavailable.
- Wispr Flow must be installed. Cyclop reads its local database without changing
  it; its undocumented format can change between Wispr versions.
- The gallery does not move or delete the original screenshot files. Watching a
  chosen folder also adds new images to the shelf.

## Layout

```
Sources/Cyclop
├── main.swift                 entry point, .accessory
├── App/
│   ├── AppDelegate.swift      menu bar icon, launch at login
│   └── Strings.swift          string lookup, current language
├── Notch/
│   ├── NotchGeometry.swift    notch size and every rect derived from it
│   ├── NotchPanel.swift       the NSPanel above the menu bar
│   ├── NotchRootView.swift    panel hit-testing + drag & drop destination
│   ├── PointerWatcher.swift   pointer sampling: hover and click-through
│   ├── PanelState.swift       one display's share: open, dragged onto, typing
│   ├── NotchScreenPanel.swift the panel as it stands on one display
│   └── NotchController.swift  one model, one panel per display
├── Model/
│   ├── NotchViewModel.swift
│   └── PrivacyMode.swift      hiding contents: sections and reveals
├── Services/
│   ├── MediaController.swift  picks the Now Playing source
│   ├── NowPlayingFeed.swift   runs the helper in perl, parses its stdout
│   ├── PlayerBridge.swift     fallback: AppleScript + media keys
│   ├── ShelfStore.swift
│   ├── ClipboardStore.swift
│   ├── ScreenshotVault.swift  clipboard screenshots onto disk
│   ├── SnippetStore.swift     snippets: reading and writing snippets.json
│   ├── ConfigStore.swift      settings: reading and writing config.json
│   ├── Support.swift          ~/Library/Application Support/Cyclop
│   ├── DebouncedWrite.swift   writes to disk no more often than needed
│   ├── NoteStore.swift        scratch notes: notes.json
│   ├── Translator.swift       online translation and language selection
│   ├── WisprDictationStore.swift  Wispr Flow history
│   ├── CurrencyStore.swift    exchange rates over the network
│   ├── TeleprompterStore.swift the script and where reading it has got to
│   ├── ScreenshotFolderWatcher.swift  screenshots saved to disk, onto the shelf
│   ├── ScreenshotGallery.swift screenshots from the selected folder
│   └── CalendarStore.swift    EventKit: next meetings and the call link
└── UI/                        NotchShape, tab panes, theme

Sources/CyclopMediaHelper
└── helper.m                   dylib for /usr/bin/perl: MediaRemote -> JSON
```

## Contributing

The original project's contribution guide is [CONTRIBUTING.md](CONTRIBUTING.md).
In this branch translation uses the network and sends text to Google.

What the app reads, what it keeps and where, where it goes on the network —
[SECURITY.md](SECURITY.md). The channel for vulnerabilities is there too:
private, no issue needed.

## Thanks

The original Cyclop is free. If you find it useful and would like to support
its author:

**[☕ Buy Me a Coffee](https://buymeacoffee.com/akalikbergenov)**

Special thanks to everyone who showed up in the first days and made the app
better: [@DontTrustMexD](https://github.com/DontTrustMexD),
[@a58becde](https://github.com/a58becde),
[@ispy4you](https://github.com/ispy4you),
[@iFuzYs](https://github.com/iFuzYs),
[@zhd-dm](https://github.com/zhd-dm),
[@komekovars](https://github.com/komekovars),
[@superkai-sdk1](https://github.com/superkai-sdk1),
[@Ariet2003](https://github.com/Ariet2003).

## Licence

MIT

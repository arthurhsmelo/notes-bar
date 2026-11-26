# Notes Bar

A minimal notes app that lives in the macOS menu bar, built around a daily rhythm:

- **Today, Tomorrow, Later this month, Later this year** — write during the day under Today; drag notes between sections.
- **Morning review** — the first time you open it each day, leftover notes come up one by one. Press `1`–`4` to send each to a section, `⌫` to mark it done.
- **Done list** — check a note off with its circle; the next morning review moves finished notes to the Done list, grouped by day. Restore any of them with one click.
- **Quick capture** — `⌥⌘N` from any app opens a small bar; `⇥` picks where the note goes, `⏎` saves.
- **Folders** — plain note lists for a dev cycle or meetings; archive them when they're over.

Notes are stored locally in `~/Library/Application Support/MenuBarNotes/notes.json`.

## Install

```bash
brew install --cask arthurhsmelo/tap/notes-bar
```

Requires macOS 14 or later, on Apple silicon or Intel.

The app isn't signed with an Apple Developer ID, so the first time you open it macOS says it can't verify the developer. Open **System Settings › Privacy & Security**, scroll down, and click **Open Anyway** next to Notes Bar. You only need to do this once per install.

## Build from source

Needs the Xcode Command Line Tools.

```bash
./build-app.sh            # builds dist/Notes Bar.app
./build-app.sh dev --install   # also copies it to /Applications and launches it
```

## Release

```bash
scripts/release.sh 1.1.0
```

Builds the app, publishes a GitHub release with the zip, and updates the cask in [arthurhsmelo/homebrew-tap](https://github.com/arthurhsmelo/homebrew-tap).

# Thock

A menu bar app that gives your Mac keyboard the sound of mechanical switches. Every sound is synthesized live, with no recordings.

- 13 switch sets: Thock, Silk, Marble (linear) · Pebble, Cocoa (tactile) · Bluebird, Spring, Typewriter (clicky) · Scissor, Felt (quiet) · Bubble, Marimba, Retro (playful)
- Separate press and release sounds, plus heavier ones for space, return, delete and shift
- Spatial audio: keys on the left play on the left
- Optional mouse-click sounds
- Goes softer or silent the moment another app starts using the mic (calls)
- Stays silent in apps you pick, e.g. Terminal or your video-call app
- ⌃⌥⌘K turns sound on or off from anywhere
- Live words-per-minute and a daily key count (key presses only, never the text)
- A log of why sound turned on, off or softer (menu → Log, or `~/Library/Logs/Thock/Thock.log`). It never records keys or text

## Build & install

```bash
./build.sh install
```

This builds `build/Thock.app`, copies it to `/Applications` and opens it. Needs macOS 13+ and the Xcode command line tools.

On first launch, allow **Thock** in System Settings → Privacy & Security → **Input Monitoring**, then hit Relaunch in the menu.

> The app is ad-hoc signed, so macOS forgets the permission after each rebuild. Remove Thock from the Input Monitoring list and add it again. If you have a signing identity, run `SIGN_ID="Apple Development: …" ./build.sh install` and the permission will stick.

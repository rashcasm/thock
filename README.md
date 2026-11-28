# Thock

A menu bar app that gives your Mac keyboard the sound of mechanical switches. Every sound is synthesized live, with no recordings.

- **32 switch sets** across Linear, Tactile, Clicky, Quiet and Playful (Chime, Woodblock, Drip, Marimba, Retro…), plus **your own sound packs**
- **Keyboard-zone spatial audio**: left keys play only from the left speaker, centre keys from both, right keys only from the right (or a smooth left→right spread)
- **Every key has its own pitch**, with Humanise (tiny pitch/loudness variation) and Follow-my-rhythm (fast bursts land harder)
- **Live 2D tone pad**: thock ↔ clack, felt ↔ open, applied in real time, plus a pitch control
- **Presets**: Office, Home, Focus, Clacky, Playful
- **Per-app rules**: a different switch per app, or mute it there
- **Ambience** under your typing: Rain, Ocean, Fire, Brown noise (generated, seamless loops)
- **Headphones-only** mode
- Separate press and release sounds, plus heavier ones for space, return, delete and shift
- Optional mouse-click sounds
- Goes softer or silent when another app is using the mic (calls); system services like Siri are ignored
- ⌃⌥⌘K turns sound on or off from anywhere
- Live words-per-minute and a daily key count (key presses only, never the text)
- A full app window (Home, Switches, Sound, Settings) with a live keyboard that lights up as you type; the menu bar keeps quick controls

### Your own sound packs

Import a folder from Switches → Your sound packs. Name files by role and number them for variety:
`down1.wav down2.wav…` (press, required), `up1.wav…` (release), `space1.wav` / `spaceup1.wav`, `mod1.wav` / `modup1.wav` (return, shift and other big keys). WAV, AIFF, MP3, M4A, FLAC and CAF all work.

## Build & install

```bash
./build.sh install
```

This builds `build/Thock.app`, copies it to `/Applications` and opens it. Needs macOS 13+ and the Xcode command line tools.

On first launch, allow **Thock** in System Settings → Privacy & Security → **Input Monitoring**, then hit Relaunch in the menu.

> The app is ad-hoc signed by default, so macOS forgets the permission after each rebuild. Run `tccutil reset ListenEvent local.thock.app` and allow it again. To make the permission stick, sign with a real identity (`SIGN_ID="Apple Development: …" ./build.sh install`), or create a self-signed code-signing certificate named **Thock Local Signing** in your login keychain; `build.sh` picks it up automatically.

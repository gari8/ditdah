# Ditdah

<h2 align="center">☕ Light up your Apple at the café.<br>Catch the eye of that someone across the room. 💘</h2>

<p align="center"><i>Your lid is the brightest thing in the coffee shop. Make it say something.</i></p>

Ditdah turns the glowing Apple logo on the back of a MacBook Pro with PROLED XDR display into a Morse code beacon.

<p align="center"><img src="docs/demo.gif" width="720" alt="Ditdah sending COFFEE in Morse code: the app on the left, the MacBook Pro lid logo blinking in sync on the right"></p>

Tap a key and its word blinks out on the lid. Type your own message, turn the knob to set the speed, or hold the space bar to key by hand.

📱 Read it back on iPhone with [TonTsu](https://apps.apple.com/app/tontsu/id6794265105), a Morse decoder by the same author.

## Download

Get the notarized DMG from [Releases](https://github.com/gari8/ditdah/releases) and drag Ditdah to Applications. Requires macOS 14 or later on Apple silicon. Macs without a controllable logo run in simulator mode, on screen only.

## Features

- Pictogram keys that send the word on them; add your own, up to 12. Press a sending key again to stop.
- Free text, a 5–25 WPM speed knob, loop, and an optional sidetone.
- Straight key: hold the on-screen key or the space bar.
- Tuck the device away to the edge of the built-in display.

## How it works

There's no public API for the logo, so Ditdah uses undocumented macOS interfaces (verified on M5 Pro, macOS 27.2). It sets CoreBrightness `LEBacklightMode` to `0` to take over, drives the `bklb-backlight` PWM device through IOKit, and always hands the logo back to macOS when idle, on quit, or before sleep. A macOS update may break this.

If the logo ever stays dark, run `sudo defaults delete com.apple.CoreBrightness LEBacklightMode` or launch Ditdah once.

## Development

```sh
swift run Ditdah      # run (add --simulate to leave the hardware alone)
swift test
```

Releases are built by GitHub Actions when a `v*` tag is pushed; see [`scripts/release.sh`](scripts/release.sh) to build one locally.

## Credits

The logo control approach follows [LogoLight / LogoCore](https://github.com/jaxmef/LogoLight) (MIT).

## License

[MIT](LICENSE)

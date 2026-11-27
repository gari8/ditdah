# Ditdah

Turn the illuminated Apple logo on the back of a MacBook Pro with PROLED XDR display into a Morse code beacon.

Ditdah looks like a little aluminum desk gadget: tap a pictogram key and its word goes out in Morse on the lid logo, type your own message, turn the knob to set the speed, or hold the space bar and key it by hand.

> Status: early prototype.

## Features

- Pictogram keys (COFFEE, BRB, BUSY, SOS, …) that send the word printed on them. Add your own, up to 12. Press a sending key again to stop.
- Free text messages, a loop switch, and a 5–25 WPM speed knob.
- Straight-key mode: hold the on-screen key or the space bar.
- Optional 700 Hz sidetone (the Tone switch), in step with the logo.
- Tuck the device away to the edge of the built-in display; a small tab stays there with the lid LED. Click it to pull the device back out.
- LCD with the character being sent, the dots and dashes, and a live waveform.
- Simulator mode on Macs without a controllable logo: everything works on screen.

## Download

Get the signed and notarized `Ditdah-x.y.z.dmg` from [Releases](https://github.com/gari8/ditdah/releases), open it, and drag Ditdah to Applications. It runs on macOS 14 or later on Apple silicon. The lid logo only lights on a MacBook Pro with PROLED XDR display; other Macs run in simulator mode.

## Build and run

Requires macOS 14 or later and Swift 6.

```sh
swift run Ditdah            # run from the package
scripts/bundle.sh           # build build/Ditdah.app (ad-hoc signed)
open build/Ditdah.app
swift test                  # Morse timing and transmitter tests
```

To make a release DMG (Developer ID signed, notarized, and stapled), see the setup notes at the top of [`scripts/release.sh`](scripts/release.sh), then run `scripts/release.sh`. `scripts/make-icon.swift` regenerates the app icon.

Flags: `--simulate` never touches the hardware, `--send "TEXT"` starts sending on launch, `--stash` starts tucked away, and `--snapshot out.png` renders the UI to an image and exits.

## How it works

There's no public API for the logo. Ditdah uses undocumented macOS interfaces, verified on a MacBook Pro (M5 Pro, `Mac17,13`) running macOS 27.2:

1. CoreBrightness `BrightnessSystemClient`: setting `LEBacklightMode` to `0` makes macOS stop driving the logo.
2. IOKit `AppleARMPWMDevice` named `bklb-backlight`: Ditdah writes `set-enabled`, `set-hz`, and `set-duty-cycle` to switch the LED.
3. When it's idle for 1.5 seconds, or on quit, sleep, or SIGTERM, Ditdah puts `LEBacklightMode` back to the value it had before. If Ditdah is killed while holding the logo, it repairs it on the next launch.

Signal timing runs on its own queue, with each edge scheduled against an absolute deadline.

If the logo ever stays dark, run `sudo defaults delete com.apple.CoreBrightness LEBacklightMode` (Apple's documented reset) or launch Ditdah once.

A macOS update may break all of this. Ditdah needs no admin rights, but it can't run in the App Sandbox, so it isn't on the Mac App Store.

The `spike/` folder holds the original feasibility experiments.

## Credits

The logo control approach follows [LogoLight / LogoCore](https://github.com/jaxmef/LogoLight) (MIT) by jaxmef.

## License

[MIT](LICENSE)

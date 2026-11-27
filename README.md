# Ditdah

Turn the illuminated Apple logo on the back of a MacBook Pro with PROLED XDR display into a Morse code beacon.

> Status: early prototype. The `spike/` folder holds the feasibility experiments.

## Spike

`spike/logoblink.swift` blinks the lid logo in Morse code. It takes the logo over from CoreBrightness (`LEBacklightMode = 0`), drives the `bklb-backlight` PWM device directly through IOKit, and hands control back to macOS when it finishes or on Ctrl-C.

```sh
swiftc -O spike/logoblink.swift -o spike/logoblink
./spike/logoblink SOS 8 60   # text, WPM, brightness %
./spike/logoblink restore    # give the logo back to macOS
```

It has been tested on a MacBook Pro (M5 Pro, `Mac17,13`) running macOS 27.2. It uses undocumented macOS interfaces, so a macOS update may break it. It needs no admin rights, but it can't run inside the App Sandbox.

## License

[MIT](LICENSE)

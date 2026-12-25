# Building Handio

This page is for developers. To just use Handio, follow the [README](README.md#set-up-once).

- **Mac app for yourself:** install Apple's Command Line Tools and [Go](https://go.dev/dl/), then run `bash Build-Mac.command`. It installs to `~/Applications`. With an Apple developer certificate your permissions stick; without one, macOS asks again after each build.
- **Mac download for others:** `./release-mac.sh` makes `Handio.dmg` for Apple silicon and Intel. It signs with a key it creates in `~/.handio-signing`. Keep that folder: a different key makes everyone grant permissions again.
- Handio was first called Palm. App IDs, the saved pairing folder and icon files keep that name so updates and pairing keep working.
- Web: `web.html` (the page) and `remote.go` (its server and the tunnel). It keeps its own tunnel and does not use your `~/.cloudflared/config.yml`.
- Mac: `main.go` (network, pairing), `host_darwin.m` (window, input, screenshots). Pairing is stored in `~/Library/Application Support/Palm/pairing.json`.
- Phone: `android/Main.java`. Run `bash android/build.sh` to rebuild `Handio.apk` (JDK 17 and Android SDK 34 or newer). It signs with a key it creates at `~/.palm-debug.jks`.
- Android uses ZXing Core 3.5.3 (`android/core.jar`, Apache 2.0, see `android/LICENSE-ZXing.txt`).
- Mac icon: edit `icon/Palm.icon` in Icon Composer, then in `icon` run `xcrun actool Palm.icon --compile . --app-icon Palm --platform macosx --minimum-deployment-target 14.0 --output-partial-info-plist /dev/null`.
- `mock_linux.go` is a Linux-only test double with simulated input.

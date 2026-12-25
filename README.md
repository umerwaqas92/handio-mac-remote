# Handio: Mac Remote & Trackpad

**Control your Mac from your phone.** Handio is a free, open source Mac remote that turns an Android phone or iPhone into a wireless trackpad, keyboard and live screen for your Mac.

[**Website**](https://umerwaqas92.github.io/handio-mac-remote/) · [**Download for Android (APK)**](https://github.com/umerwaqas92/handio-mac-remote/releases/latest) · [Set up](#set-up-once) · [iPhone](#iphone-or-away-from-home) · [Questions](#questions)

<p align="center">
<img src="docs/android-trackpad.png" width="240" alt="Android phone used as a Mac trackpad and keyboard, showing the live Mac screen">
<img src="docs/android-start.png" width="240" alt="Handio start screen on Android with three setup steps">
<img src="docs/mac-window.jpg" width="300" alt="Handio on macOS showing the code to connect an iPhone">
</p>

## What it does
- **Phone as a trackpad for Mac:** move, click, right-click, drag and scroll with two fingers.
- **Remote keyboard:** type on your phone, plus arrows, Esc, Tab, copy, paste and undo.
- **See your Mac screen on your phone:** pinch to zoom, and tap the picture to click that spot.
- **Android app over Wi-Fi:** direct and encrypted, with no account and no cloud.
- **iPhone and any other phone:** opens as a web page, with nothing to install.
- **Control your Mac away from home:** an optional Cloudflare Tunnel link, off until you turn it on.
- **Small and easy to read:** Go, Objective-C and Java. No ads and no tracking.

You need a Mac with macOS 14 or newer. The Android app needs Android 10 or newer.

> Handio is new. It has been tested on few devices, so please [report anything that breaks](https://github.com/umerwaqas92/handio-mac-remote/issues).

## Set up (once)

**On the Mac**

Download this project first: green **Code** button → **Download ZIP**, then open the ZIP.

1. Install Go from https://go.dev/dl/ (open the download and click through).
2. Open Terminal, type `bash` and a space, drag `Build-Mac.command` into the window, and press Return. If Apple's tools start installing, let them finish and do this step again.
3. The Handio window opens. Next to "Let the phone control this Mac", click **Allow…** and turn Handio on.
4. To see the Mac on your phone, click the second **Allow…**, turn Handio on, then click **Restart**.
5. If macOS asks about incoming connections or the local network, choose Allow.

**On an Android phone**
1. On the phone, download `Handio.apk` from the [latest release](https://github.com/umerwaqas92/handio-mac-remote/releases/latest) and open it. If Android asks, allow installing from that app.
2. Open Handio, tap **Scan Mac code**, and point it at the code on the Mac.

After this, just open Handio on both. The phone connects by itself.

## iPhone, or away from home
1. Install Cloudflare's free helper on the Mac: `brew install cloudflared`, or use the download button Handio shows you.
2. In the Handio window choose **iPhone or remote**.
3. Choose one:
   - **Quick link:** click **Turn on**. No account needed. The link changes every time.
   - **My own address:** type an unused name on your Cloudflare domain, like `mac.example.com`, and click **Turn on**. Sign in if your browser asks. The link stays the same, so on iPhone you can use Share → **Add to Home Screen**.
4. Scan the code with the phone's camera.

Click **Turn off** when you finish. Quitting Handio also turns it off. The Mac must be awake.

## Using it
| Do this | To |
|---|---|
| Slide one finger | Move the pointer |
| Tap / double-tap | Click / double-click |
| Slide two fingers | Scroll |
| Tap two fingers | Right-click |
| Tap **Drag**, slide, tap **Let go** | Drag something |
| Tap the Mac picture | Click that spot |
| Pinch the picture, or tap **−** / **+** | Zoom out or in. Zoom all the way out to see the whole Mac |
| Drag the picture | Look around when it is zoomed. It also follows the pointer |
| Turn the phone sideways | Fill the phone with the Mac |
| Tap **Hide screen** | More room for the trackpad |

## If something is wrong
| Problem | Fix |
|---|---|
| Can't reach your Mac | Open Handio on the Mac, wake it, and use the same Wi-Fi on both. Guest Wi-Fi often blocks this |
| It worked before, but not on this Wi-Fi | The Mac's address changed. Scan the code again |
| "Your Mac is blocking control" | In the Handio window click **Allow…** and turn Handio on |
| No picture | Allow the screen on the Mac, then choose **Restart Handio** |
| Can't find the code | Click the hand icon in the Mac's menu bar, then **Open Handio** |
| The phone says "App not installed" | Uninstall the older Handio first |
| Permissions ask again after rebuilding | Without an Apple developer certificate, macOS ties them to each build. With one (free in Xcode → Settings → Accounts), they stick |
| Handio is on in System Settings but still blocked | Remove it from that list with **−**, then click **Allow…** in Handio again |

## Questions
**Can I use my Android phone as a trackpad for my Mac?**
Yes. Install the Android app, scan the code on your Mac once, and the phone works as a wireless trackpad and keyboard over Wi-Fi.

**Can I control my Mac from an iPhone?**
Yes, through Safari. There is no App Store app. Turn on **iPhone or remote** on the Mac and scan the code with the iPhone camera. This needs internet, because it goes through Cloudflare.

**Does it work when I am not at home?**
Yes, with the same **iPhone or remote** option. The Mac must be awake.

**Is it free?**
Yes, free and open source under the MIT license.

**Does it work with Windows or Linux?**
No, Handio controls Macs only.

**How is it different from Screen Sharing or VNC?**
Handio is made for a phone: big buttons, a real trackpad area and one-time pairing. It does not send sound or files.

## Safety
Anyone with the code and access to your Wi-Fi can control your Mac, so keep it private. Pairing is remembered, even after Handio quits. To cut off every phone, click the hand icon and choose **Unpair phones…**. While Handio is quit, nobody can connect. Never forward Handio's port (47800) on your router. The link is encrypted, and the phone only accepts the Mac it scanned.

**Remote access** puts a door to your Mac on the internet, so turn it on only when you need it. The code is the key: never post or forward it. After 20 wrong codes it switches itself off. A quick link gets a new code each time. The code for your own address stays the same until you choose **Unpair phones…**. Cloudflare carries the traffic and could technically see it, including your screen and typing. With your own address, you can add a login page in front using Cloudflare Access.

To remove your own address for good, delete the `palm-…` tunnel and its DNS record in your Cloudflare dashboard.

## For developers
- Handio was first called Palm. App IDs, the saved pairing folder and icon files keep that name so updates and pairing keep working.
- Web: `web.html` (the page) and `remote.go` (its server and the tunnel). It keeps its own tunnel and does not use your `~/.cloudflared/config.yml`.
- Mac: `main.go` (network, pairing), `host_darwin.m` (window, input, screenshots). Pairing is stored in `~/Library/Application Support/Palm/pairing.json`.
- Phone: `android/Main.java`. Run `bash android/build.sh` to rebuild `Handio.apk` (JDK 17 and Android SDK 34 or newer). It signs with a key it creates at `~/.palm-debug.jks`.
- Android uses ZXing Core 3.5.3 (`android/core.jar`, Apache 2.0, see `android/LICENSE-ZXing.txt`).
- Mac icon: edit `icon/Palm.icon` in Icon Composer, then in `icon` run `xcrun actool Palm.icon --compile . --app-icon Palm --platform macosx --minimum-deployment-target 14.0 --output-partial-info-plist /dev/null`.
- `mock_linux.go` is a Linux-only test double with simulated input.

## License
[MIT](LICENSE). Handio is an independent project and is not affiliated with Apple, Google or Cloudflare. Mac, macOS and iPhone are trademarks of Apple Inc.

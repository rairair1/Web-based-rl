# RuneLite Web for iOS

A native iPhone and iPad app for RuneLite Web. It opens your own RuneLite Web server
full screen, the same page Safari shows, and adds what a web page can't do on iOS.

**It does not run RuneLite on the phone.** RuneLite still runs, unmodified, on your
server (see the [main README](../README.md)). Running RuneLite itself on iOS isn't
possible: iOS allows no JVM with a JIT, Jagex permits only the official RuneLite build,
and RuneLite has rejected a mobile client
([docs/feasibility.md](../docs/feasibility.md)).

## What the app adds over Safari

| | Safari / Home Screen web app | iOS app |
|---|---|---|
| Edge swipes | Swipes near the screen edges can open Control Center or go home mid-drag | Edges go to the game first; iOS needs a second swipe |
| Home indicator | Always visible | Hidden while playing |
| Long-press feedback | Visual ring only (iOS has no web vibration API) | Ring plus a Taptic Engine tap |
| Jagex Account login | Web storage | iOS Keychain, on this device only (no iCloud sync, not restored to other devices) |
| Screen lock | Phone can dim and lock while you wait on a long action | Stays awake while a server is open |
| Servers | One Home Screen icon per server | A server list; reopens the last one on launch |
| Export profiles | Download prompt | Share sheet (Files, AirDrop and so on) |

Touch controls, settings and profiles are the web app's, so they are identical in
both.

## Build and install

You need a Mac with Xcode 16 or later, and an Apple ID. A free Apple ID can install
the app on your own devices for 7 days at a time; a paid developer account for a year.

```sh
brew install xcodegen
cd ios
xcodegen generate          # creates RuneLiteWeb.xcodeproj from project.yml
open RuneLiteWeb.xcodeproj
```

In Xcode:
1. Select the **RuneLiteWeb** target → **Signing & Capabilities**. Pick your team and
   change the bundle identifier (`com.example.RuneLiteWeb`) to one of your own.
2. Connect your iPhone or iPad, select it as the run destination, and press **Run**.
3. The first time, on the device, allow the developer in **Settings → General → VPN &
   Device Management**, and turn on **Developer Mode** if iOS asks.

## Use

1. Tap **+** and enter your server's address, for example `pc.tailnet.ts.net` or
   `play.example.com/sam`. Without a scheme, LAN addresses (`192.168.1.20:8080`,
   `pc.local`) use `http://` and everything else `https://`.
2. Tap the server and sign in with your `RLWEB_PASSWORD`. The login cookie is kept, as
   in Safari.
3. To return to the list, open ⚙ Settings → **Change server**.

A Jagex Account login saved in Safari doesn't carry over: load `credentials.properties`
again in the app (⚙ Settings → **Jagex Account**). Deleting a server from the list also
deletes any login saved for it.

## Notes

- The app only talks to the server you entered. Links to other sites open in Safari,
  and only the server's own page can use the app's features.
- It accepts plain `http://` so that LAN servers work. Use HTTPS, for example with
  Tailscale, whenever you play away from home.
- Not for the App Store: the app is for installing on your own devices. It is not
  affiliated with RuneLite or Jagex.
- CI (`.github/workflows/ios.yml`) builds the app for the simulator, unsigned, on every
  change to `ios/` or `web/`.

## Layout

```
project.yml                     XcodeGen spec (targets, Info.plist keys, iOS 16+)
RuneLiteWeb/SceneDelegate.swift server list, opens the game full screen
RuneLiteWeb/ServerListView.swift SwiftUI server list and editor
RuneLiteWeb/Server.swift        server model, address parsing, saved list
RuneLiteWeb/GameViewController.swift  WKWebView host: gestures, dialogs, downloads
RuneLiteWeb/NativeBridge.swift  injects window.rlwebNative, message handler
RuneLiteWeb/KeychainStore.swift Keychain storage per server origin
../web/js/native.js             the page's side of the bridge
```

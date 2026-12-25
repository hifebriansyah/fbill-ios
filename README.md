# fbill for iOS

The native iPhone and iPad app of [fbill](https://github.com/hifebriansyah/fbill-web) (`../fbill-web`): take a photo of a bill, and the shop, date, items and total are
read and kept online. Swift and SwiftUI, no WebView, no packages; iOS 17 and later. There is also an [Android app](https://github.com/hifebriansyah/fbill-android) (`../fbill-android`).

## What it does

- **Add**: take a photo with the phone's camera, choose photos (up to 20), or type a bill. Photos are made smaller first (longest side 2000 pixels), which also
  removes the place where they were taken.
- **No connection?** The photo waits on the phone and is sent the next time fbill is opened.
- **Bills by month** with the sum, and **search** in shops and items. Tap a bill to see the photo (it can be zoomed) and to correct everything that was read.
- **Sign in with Google** in the browser. The key of the phone is in the keychain.
- **100 scans a day** for everybody together, 30 for one person. After that photos are still saved, and scanned on another day when fbill is opened.
- **Your account**: sign out, or delete everything.

Not here, but on Android: sharing a photo to fbill from another app (it needs a share extension).

## Build

Needs Xcode 16 or later. Open `Fbill.xcodeproj` and run it. For a real iPhone, choose your team under Signing.

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild test -project Fbill.xcodeproj -scheme Fbill -destination 'platform=iOS Simulator,name=iPhone 16'
```

A debug build in the simulator can use a server on this computer (see "Run it here" in the website's README):

```bash
SIMCTL_CHILD_FBILL_SERVER=http://localhost:8787 xcrun simctl launch booted id.situs.fbill
```

`SIMCTL_CHILD_FBILL_TOKEN` gives it a key, to skip the sign-in.

## Files

| File | What it is |
|---|---|
| `Bill.swift` | a bill, and how amounts, dates and months are written |
| `Api.swift` | the server's API, the sign-in, the keychain |
| `Photos.swift` | the photos that wait on the phone, and making them smaller |
| `AppModel.swift` | what happens: the list, sending and scanning, saving |
| `UI/` | the screens |
| `tools/make_icons.py` | the Lucide icons and the app icon (which comes from `../fbill-web/tools/make_icons.py`) |

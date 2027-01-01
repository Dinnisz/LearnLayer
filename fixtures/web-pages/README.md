# Web pages

Pages a student could have open (a sheet, a Moodle quiz, a form, KaTeX, lists, code, a table), with what a click on each
place must read (`clicks.json`) and the pieces Safari's engine gave for them (`readings.json`), which
`app/core/anywhere/webPage.test.ts` reads.

To read them again after a change to `WebPageReader.swift`, without touching the screen: `probe/host.swift` shows the
pages in WebKit in windows off every screen, and `probe/main.swift` reads each click as ⌥-click would. The terminal needs
the Accessibility permission. From `fixtures/web-pages`:

```
N=../../app/src-tauri/macos-native/Sources/LearnLayerNative
swiftc -O probe/host.swift -o /tmp/webhost
swiftc -O probe/main.swift $N/AccessibilityReader.swift $N/WebPageReader.swift $N/ScreenGrab.swift $N/Bridge.swift -o /tmp/webprobe
mkdir -p /tmp/web && /tmp/webhost /tmp/web clicks.json pages/*.html &   # prints «ready»
/tmp/webprobe $! /tmp/web                                              # writes /tmp/web/readings.json
```

`readings-chrome.json` holds the pieces Chrome itself gave for the pages it gives differently, read on 2027-01-01 in a
window of its own, in the same shape.

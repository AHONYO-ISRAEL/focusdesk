# FocusDeck Desktop Widget Extension (macOS 14+)

SwiftPM cannot build or sign a `.appex` WidgetKit extension bundle directly. All widget code, shared `Codable` snapshot models, deep-link routing, and entitlements are included here for an Xcode macOS App + Widget Extension project:

1. Create a **macOS App** Xcode project named `FocusDeck` (minimum deployment **macOS 14.0**), and add the `Sources/FocusDeck` files plus the local `FocusDeckShared` package product (or `Sources/FocusDeckShared` files).
2. Add a **Widget Extension** target (`FocusDeckWidgetExtension`) and include all `.swift` files from `WidgetExtension/` along with `FocusDeckShared`, `Info.plist`, and `FocusDeckWidget.entitlements`.
3. Enable **App Groups** on **both** targets with identifier:
   ```
   group.com.focusdeck.shared
   ```
4. Register the custom URL scheme in the main app's `Info.plist` (`CFBundleURLTypes`):
   - Scheme: `focusdeck`
   - Supported routes:
     - `focusdeck://home`
     - `focusdeck://planning?week=<unix>`
     - `focusdeck://activity/<uuid>`
     - `focusdeck://free-launch`
5. Build and run the main `FocusDeck` app once so it writes the initial `widget-snapshot.json` into the shared App Group container, then add **Daily Pulse**, **Today's Focus**, or **Weekly Overview** from the macOS Desktop Widget gallery.

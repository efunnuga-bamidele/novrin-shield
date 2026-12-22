# Changelog

## 1.4.0

- **Mac**: rebuilt in native Swift, with the same look, scans, quarantine and settings. It needs macOS 14 or later.
  - Scans run one at a time, Stop works at once, and a scan you stop no longer replaces the last result.
  - Deleting a file from quarantine asks first.
  - Only a check-up you ask for moves through the areas; the half-hourly one is silent. Coming back from System Settings checks again.
  - A new download is scanned once, and files that arrive together are scanned together.
  - Quitting no longer breaks off an installation of ClamAV.

## 1.3.0

- **Mac**: a menu-bar app (Electron, Apple Silicon and Intel) with the security score, ClamAV scans with quarantine, firewall and stealth switches, and encrypted DNS through a Quad9 profile. Built as a `.dmg` by the release workflow and tested in CI. There is no USB protection on Mac.
- The Mac window moves like the Linux widget: a check-up that lights each area in turn, a score ring that counts up and animated switches.

## 1.2.0

- **New look** on the desktop and on Android, the same design as Novrin VPN and Novrin Memory Guard.
  - A deep navy window with glass tiles.
  - A **check-up**: the active check grows into a large card (on the desktop a 2×2 tile that moves to each check in turn), finished checks show their result, and the rest wait their turn.
  - A **score ring** with the grade when it is done. Results that need attention are amber, results that could not be checked are grey, and none are red.
  - Click or tap a result for what was found, why it matters, and the button to fix it.
- **Desktop**:
  - Settings (scans, firewall, encrypted DNS, USB devices) move into one sheet, with every control kept.
  - A compact tray popup with the score and a Check button.
  - Keyboard reach.
  - Plain wording throughout.
  - A check that never answers is shown as "Couldn't be checked" after 15 seconds, instead of waiting for good.
- **Android**:
  - The app opens on a Check button instead of starting at once. Stop keeps your last report.
  - The open Wi-Fi notice lives in Settings, and a line on the main screen warns when notifications are off.
  - Larger text, TalkBack labels and announcements, and touch targets of at least 48 dp.
  - Tablets show the details beside the list.
  - The status bar no longer overlaps the app.

## 1.1.1

- Linux: the Downloads scan waits for downloads to finish, skips when nothing is new, and is capped
  in memory. It starts once Downloads has been quiet for 10 seconds (at most 5 minutes while
  something keeps writing), so a burst of saves is one scan and a download is scanned once the
  browser has finished it, never as a `.part` or `.crdownload` file or an empty placeholder. Before
  loading the signature database (about 1 GB) it works out which files are new; a file already
  scanned and not changed, replaced or rewritten since (same size, modification and change time,
  same inode), or restored from quarantine, is not scanned again, and with nothing new no scanner
  starts. Changes made while it runs are looked at before it ends.
- Linux: a file still being written when the 5 minutes are up is left out and scanned once, when
  it has settled; a file dated in the future cannot hold the Downloads scan.
- Linux: the Downloads scan and the weekly scan are held to `MemoryHigh=1200M` and
  `MemoryMax=1600M` with no swap (`MemorySwapMax=0`), and the scanner is the first the kernel kills
  when memory runs out (`OOMScoreAdjust=1000`). A scanner stopped for lack of memory is reported
  as "scan skipped: not enough memory" (a notification, the log, a failed unit), never as a clean
  or finished scan, even after it reported a threat, and the Downloads scan tries those files
  again at the next change.
- Android: no change; the version follows the Linux release.

## 1.1.0

- Novrin Shield for Android (`org.novrin.shield`, Android 10 and later, phone and tablet): a
  check-up with a score from 0 to 100, like the desktop's security score. It checks the screen
  lock, the age of the security patch, developer options and USB debugging, apps allowed to
  install other apps, apps with an accessibility service or device admin rights, apps holding
  risky permissions (SMS, call log, location in the background; camera and microphone are listed
  for review) and Private DNS (it offers Quad9, `dns.quad9.net`). Each check explains itself and
  opens the Android settings page that fixes it; app findings open each app's settings page.
- What it cannot do: it is not an antivirus. Android does not let an app scan other apps or their
  files, or run a firewall, so it does neither. It has no internet permission and makes no
  network connections.
- An optional notice when the phone joins an open Wi-Fi network, with a tap to Novrin VPN. It
  needs Android 12 or later and works only where Android reports the network's security type
  without location access; the app never asks for location. If notifications are refused, the
  notice's setting has a button to the app's notification settings, and the warning clears when
  they are on.
- The signed APK, `novrin-shield-1.1.0.apk`, is attached to the release next to the RPM.
- Linux: no change; the version follows the Android app.

## 1.0.1

- App icon: a two-tone shield with a check mark (`org.novrin.shield`, SVG and 256 px PNG). The Start
  menu entry and the dock use it instead of the theme's generic `security-high` glyph; the tray icon is
  unchanged.

## 1.0.0

- Extracted from the Novrin OS repository (`efunnuga-bamidele/novrin`) with its git history.
  No behaviour change: the antivirus command, the firewall, DNS and USB helper, the open Wi-Fi
  dispatcher, the USB notifier, polkit files, firewall zones, systemd units, ClamAV settings, tray
  widget and desktop entry are the files the OS shipped.
- The tray widget's metadata now gives its licence as MIT, like the rest of the repository
  (it said GPL-2.0-or-later).
- Packaged as a noarch RPM (`novrin-shield-1.0.0-1.noarch.rpm`), built and checked in CI; the
  weekly scan timer and the USB notifier are enabled for every user by a systemd user preset.

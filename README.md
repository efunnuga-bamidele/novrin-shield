# Novrin Shield

Security for Novrin in one place: a security score, virus scans, the firewall, encrypted DNS and
USB protection. It lives in the system tray as a Plasma widget and opens as a window from the
Start menu.

- **Security score**: 0 to 100 from the firewall, encrypted DNS, kernel hardening, USB protection,
  SELinux, Secure Boot and automatic updates; the tray icon takes its colour.
- **Virus scans**: ClamAV, run as you and never as root, at the lowest CPU and disk priority. Quick
  or full scans, a weekly quick scan, and optional real-time protection for new files in
  Downloads. Threats move to a quarantine you can restore from or delete.
- **Firewall**: firewalld zones `novrin-home` and `novrin-public` (strict); open Wi-Fi networks
  join `novrin-public` automatically unless you turn that off.
- **Encrypted DNS**: Quad9 over TLS, strict, opportunistic (the default, so sign-in pages on
  hotel or café Wi-Fi keep working) or off.
- **USB protection**: USBGuard allows the devices plugged in now and every keyboard and mouse; a
  newly plugged-in device is blocked, and a notification offers Allow or Keep blocked.

Changes run as root through polkit: an administrator strengthening protection is not asked for a
password, and weakening it asks for the administrator's password.

## Installing

Included in Novrin; updates arrive with system updates.

## Android

Novrin Shield for Android (`org.novrin.shield`, Android 10 and later; phone and tablet use the same
APK). Install it from the Novrin Store, or download `novrin-shield-X.Y.Z.apk` from the
[latest release](https://github.com/efunnuga-bamidele/novrin-shield/releases/latest) and open it on
the phone (Android asks you to allow installs from the app you opened it with).

It is a check-up with a score from 0 to 100 (good from 80, fair from 50, needs attention below),
like the desktop's security score. It checks:

- the screen lock;
- the age of the security patch (attention after 90 days);
- developer options and USB debugging;
- apps allowed to install other apps;
- apps with an accessibility service or device admin rights;
- apps holding risky permissions: SMS, call log, location in the background (camera and
  microphone holders are listed for review);
- Private DNS (it offers Quad9, `dns.quad9.net`, with a copy button; an app cannot set it).

Each check explains itself and opens the Android settings page that fixes it; app findings open
each app's settings page. A check Android hides is shown as unknown and does not lower the score.
An optional notice tells you when the phone joins an open Wi-Fi network, with a tap to Novrin VPN.

What it cannot do: it is not an antivirus. Android does not let an app scan other apps or their
files, or run a firewall, so it does neither. It has no internet permission and makes no network
connections. The open Wi-Fi notice needs Android 12 or later and works only where Android reports
the network's security type without location access; the app never asks for location.

The Gradle project is in `android/` (JDK 17, Android SDK with platform 35):

```
cd android && ./gradlew testDebugUnitTest lintDebug assembleDebug
```

## Mac

Novrin Shield for Mac (Apple Silicon and Intel, macOS 14 or later). Install it from the Novrin Store, or download the
`.dmg` from the [latest release](https://github.com/efunnuga-bamidele/novrin-shield/releases/latest):
`novrin-shield-X.Y.Z-universal.dmg`, which runs on Apple Silicon and Intel Macs.

The app is not signed with an Apple Developer ID, so the first time macOS says it can't check the
developer. Open it once from System Settings → Privacy & Security → Open Anyway (on older macOS,
right-click the app and choose Open). After that it opens normally.

It lives in the menu bar, with a security score from 0 to 100 (good from 80, shown in teal, amber
below). The score uses FileVault, the firewall, stealth mode, System Integrity Protection,
Gatekeeper, automatic security updates, encrypted DNS, Remote Login and Screen Sharing being off,
and the screen lock.

- **Virus scans**: ClamAV from Homebrew (the app offers to install it), run at the lowest priority.
  Threats move to a quarantine; there is a weekly quick scan and optional watching of Downloads.
- **Firewall and stealth mode**: the switches ask for the administrator password.
- **Encrypted DNS**: Quad9, over HTTPS by default or TLS if you prefer. The app opens a profile and
  you approve it in System Settings. macOS has no strict or opportunistic modes.

There is no USB protection on Mac: macOS has no USBGuard equivalent.

The app is written in Swift, in `macos/`. It builds on
[novrin-kit](https://github.com/efunnuga-bamidele/novrin-kit), cloned next to this repository:

```
cd macos && scripts/test.sh && scripts/build-app.sh --dmg
```

A release: push the tag, wait until GitHub has made the release, then add the signed `.dmg` from the Mac that holds the
signing identity:

```
NOVRIN_SIGN=IDENTITY macos/scripts/attach-to-release.sh
```

## Android release signing

A `vX.Y.Z` tag builds the release APK signed with the app's key, which lives only in GitHub Actions
secrets. Create the key once, on your own computer:

```
scripts/make-android-keystore.sh            # writes ~/novrin-shield-release.jks, alias novrin-shield
```

It asks for a password without showing it and prints the `gh secret set` commands for the four
secrets: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and
`ANDROID_KEY_PASSWORD`. Back up the keystore and its password offline: without them no update can
be signed with the same key. A release run without all four secrets fails before building and
names the missing ones. Without the keystore variables a local `assembleRelease` builds an
unsigned `app-release-unsigned.apk`.

## Layout

| Path | Installed as |
| --- | --- |
| `linux/bin/novrin-shield` | `/usr/bin/novrin-shield`, the antivirus command the widget runs |
| `linux/libexec/novrin-shield-net` | `/usr/libexec/novrin-shield-net` (and `/usr/bin/novrin-shield-net`), firewall, DNS, USB and score |
| `linux/libexec/novrin-usb-notify` | `/usr/libexec/novrin/novrin-usb-notify`, the blocked-USB notification |
| `linux/networkmanager/60-novrin-open-wifi` | `/usr/lib/NetworkManager/dispatcher.d/`, open Wi-Fi to `novrin-public` |
| `linux/polkit/` | `/usr/share/polkit-1/actions/` and `rules.d/` |
| `linux/firewalld/` | `/usr/lib/firewalld/zones/`, the `novrin-home` and `novrin-public` zones |
| `linux/systemd/novrin-shield-*`, `novrin-usb-notify.service` | `/usr/lib/systemd/user/`, the weekly scan, real-time protection and USB notification |
| `linux/systemd/novrin-clamav.tmpfiles.conf` | `/usr/lib/tmpfiles.d/novrin-clamav.conf` |
| `linux/systemd/novrin-clamav-freshclam-once.timer.conf` | `/usr/lib/systemd/system/clamav-freshclam-once.timer.d/novrin.conf` |
| `linux/plasmoid/org.novrin.shield/` | `/usr/share/plasma/plasmoids/org.novrin.shield/`, the tray widget |
| `linux/applications/org.novrin.shield.desktop` | `/usr/share/applications/`, the Start menu entry |

Run `novrin-shield` or `novrin-shield-net` with no arguments for their commands.

## Tests

```
bash tests/test-novrin-shield-av.sh
bash tests/test-novrin-shield-net.sh
bash tests/test-shield-plasmoid.sh
bash tests/test-usb-notify.sh
shellcheck linux/bin/* linux/libexec/* linux/networkmanager/* tests/*.sh scripts/*.sh
```

The tests use stand-ins for `clamscan`, `firewall-cmd`, `nmcli`, `resolvectl`, `usbguard`,
`pkexec` and the rest in a temporary folder, so they change nothing on the machine. Each prints
`ok` or `FAIL` per case and ends with `N passed, M failed`. They need `bash`, `python3` and
`node`; `qmllint` is used when present.

How the Novrin OS image installs, places and configures the app (installing ClamAV and USBGuard,
the default firewall zone, the default DNS and hardening settings) is checked in the OS repository
([docs/os-side-checks.md](docs/os-side-checks.md)).

## Building the RPM

`scripts/build-rpm.sh` builds `dist/novrin-shield-VERSION-1.noarch.rpm` from the committed tree (needs `rpmbuild`, `systemd-rpm-macros` and `git`).
CI builds it in Fedora 45 and checks it with `scripts/check-rpm.sh` against `packaging/files-expected.txt`; a `vX.Y.Z` tag matching `VERSION` makes a release with the RPM and the signed Android APK.
The weekly scan timer and the USB notifier are enabled for every user by a user preset; ClamAV's and USBGuard's own units and the default firewall zone are left to the OS.

## Design

[docs/design.md](docs/design.md)

## Licence

MIT, see [LICENSE](LICENSE).

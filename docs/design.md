# Novrin VPN and Novrin Shield as standalone apps: design

Date: 13 Dec 2026. Status: approved by the user, 13 Dec 2026.
Once approved, this file is committed to each new repo as `docs/design.md` (the OS repo gets a pointer).

## Why

Novrin VPN and Novrin Shield are Novrin's own apps, but today their code is mixed into the OS repo
(`efunnuga-bamidele/novrin`, public, formerly `aevora_`). The user wants each one to be a product of its own:
its own repo, its own versions and releases, listed in the Novrin Store beside the other BJTM apps,
with a version for their phone (POCO X7) and tablet (Galaxy Tab S9 FE). The VPN also gets a feature
the user needs now: reconnect to the last country they used, not NordVPN's recommended server
(today this is worked around by hand with `nordvpn set autoconnect on <Country>`).

## Goals

1. Two new public repos, `efunnuga-bamidele/novrin-vpn` and `efunnuga-bamidele/novrin-shield`,
   each holding the app's desktop code, tests and CI, and an `android/` app.
2. Each repo's CI tests the code and, on a version tag, builds an RPM attached to a GitHub release.
3. The Novrin OS image installs those RPMs (pinned version and checksum) and no longer carries the
   code. What the laptop runs is unchanged apart from the fixes and the new feature below.
4. Each app has one Novrin Store listing with a Linux RPM and an Android APK.
5. VPN: "Reconnect to my last country", on by default.
6. The rename bug: VPN settings left in `/etc/aevora/vpn` move to `/etc/novrin/vpn`.
7. Android versions of both, scoped to what Android actually allows.

## Non-goals

- Running on desktops other than Novrin (the user chose Novrin only, 13 Dec 2026). No Flatpak, no
  AppImage, no separate desktop window: the apps keep opening as their Plasma widget in a window
  (`plasmawindowed org.novrin.vpn` / `org.novrin.shield`), as today.
- Google Play publishing. The Android apps ship through the Novrin Store only.
- New desktop features beyond the last-country feature and the rename fix.
- An Android antivirus or system firewall (see Android, below).

## Anti-goals (a failure even if it "works")

- The laptop loses protection during the move: kill switch, open Wi-Fi auto-connect, firewall
  zones, USB protection or scheduled scans stop working or reset to defaults after the update.
- The OS image and the app repo both install the same files, or disagree about them.
- Any VPN key, password or account token shows up in logs, the repo, the catalog or CI output.
- The Android Shield claims it scans for viruses or protects the device in ways it cannot.
- Using an unofficial NordVPN API to pull WireGuard credentials into the Android app.

## Constraints

- The OS image is Fedora bootc on Aurora (`desktop/image/Containerfile`, `build_files/build.sh`).
  Changes reach the laptop through a merged release, `publish.yml`, `bootc upgrade` and a restart
  the user chooses. No reboot or live-session change without asking.
- Releases go to `main` as "Release N: … (#PR)" after all-green `premerge.yml`. No repo creation,
  publishing or merge to main without the user's explicit yes.
- `/etc` on bootc is merged three ways: files the image no longer ships but the machine changed
  stay behind. This is why `/etc/aevora/vpn/autoconnect` survived the rename.
- Root parts stay behind polkit exactly as today (the strengthen-free / weaken-asks-password rules).

## Approaches considered (packaging)

1. **RPM per app, installed by the OS image (chosen by the user).** Standard package metadata
   (file ownership, `rpm -V`, clean removal), fits polkit/systemd/NetworkManager parts, and gives
   the Store a real Linux download. Desktop fixes still reach the laptop via an image build.
2. Image layer per app, copied into the OS image. No RPM tooling, but no package metadata and
   nothing meaningful for the Store's Linux entry.
3. Store installs to the home folder, root parts stay in the OS. Splits each app across two repos;
   never really standalone. Dropped.

## Design

### Repo layout (both repos alike)

```
novrin-vpn/
  linux/
    bin/novrin-vpn
    libexec/novrin-vpn-killswitch
    networkmanager/61-novrin-vpn-untrusted
    polkit/49-novrin-vpn.rules, org.novrin.vpn.policy
    systemd/novrin-vpn-killswitch.service
    plasmoid/org.novrin.vpn/...          (main.qml, FullView.qml, kit/, metadata.json)
    applications/org.novrin.vpn.desktop
    icons/hicolor/scalable/apps/org.novrin.vpn.svg, 256x256/apps/org.novrin.vpn.png   (the app icon, see Icons)
    plasma-updates/aevora-2026-12-vpn.js
    compat/                                (aevora-vpn shim and old .desktop, while the OS keeps them)
  tests/                                   (moved from the OS repo, paths updated)
  packaging/novrin-vpn.spec
  android/                                 (Gradle project, see Android)
  docs/design.md, README.md, CHANGELOG.md, LICENSE
  novrin-store.json
  .github/workflows/ci.yml, release.yml
```

`novrin-shield` mirrors it: `bin/novrin-shield`, `libexec/novrin-shield-net` (plus the
`/usr/bin/novrin-shield-net` link), `libexec/novrin-usb-notify`, polkit pair
`org.novrin.shield-net.policy` / `49-novrin-shield-net.rules`, `networkmanager/60-novrin-open-wifi`,
system unit `novrin-usb-notify.service` and user units
`novrin-shield-{realtime.path,realtime.service,scan.service,scan.timer}` (user presets, matching
today's `systemctl --global enable`), the ClamAV tmpfiles/timer drop-ins,
`firewalld/novrin-{home,public}.xml`, `usbguard/IPCAccessControl-wheel`, plasmoid, .desktop,
fallback icon, plasma update, compat shims.

**Stays in the OS repo** (Novrin's own, not the apps'): the NordVPN install and everything tied to
it (`novrin-nordvpn-group`, its service and sysusers file, build.sh ~L886-960); the default firewall
zone choice and usbguard daemon settings; the Novrin icon themes and their generator
(`tools/make-icons.py`, which draws the VPN/Shield status icons in each look's accent); the
`/etc/aevora` → `/etc/novrin` migration (a rename artefact, removed later with the other compat
parts).

**Icons:** the coloured status icons (the tray glyphs) stay theme assets in the OS's five Novrin
themes, so a new look needs no app release. Each app has its own icon in hicolor (SVG and 256 px
PNG), used by its Start entry and the dock, and the Store listing shows the same picture: VPN
`org.novrin.vpn` (a shield with the N), Shield `org.novrin.shield` (a two-tone shield with a check
mark). The user's choice, 13 Dec 2026; was a plain fallback and the themes' `network-vpn` /
`security-high` glyphs.

**History:** the OS repo is already public, so publishing these paths' history exposes nothing new;
still, a secrets scan (gitleaks) of the filtered history is a gate before the first push.

Sources are moved with history (`git filter-repo` on a copy of the OS repo, keeping only these
paths), so `git log` of each file still tells its story. The `kit/` QML folder is duplicated today
in both plasmoids; each repo keeps its own copy (sharing it is not worth a third package).

### The RPM

- Name `novrin-vpn` / `novrin-shield`, `noarch` (bash, QML, SVG, config). Version = repo tag
  (`v1.0.0` → `1.0.0-1`). Built in CI with `rpmbuild` in a Fedora container matching the image's
  Fedora release.
- `Requires:` what the code calls: VPN `bash nftables NetworkManager polkit wireguard-tools`
  (nmcli), `plasma-workspace` (plasmawindowed); Shield `clamav clamav-update clamd firewalld
  usbguard polkit`. NordVPN is **not** a dependency: it comes from NordVPN's own repo and stays
  installed by the OS build, and `novrin-vpn` already reports "Not installed" without it.
- Units are enabled through systemd preset files in the RPM (system presets for system units, user
  presets for Shield's user units), so the image gets exactly what it enables today. The only scriptlets
  are the standard %systemd_post/%systemd_preun/%systemd_postun; none edits config the OS owns.
- Novrin-specific choices stay in the OS build, not the RPM: `firewall-offline-cmd
  --set-default-zone=novrin-home`, usbguard.service left disabled and its daemon.conf edits, the
  NordVPN install. The OS build's existing assertions (build.sh L507-555 and the VPN ones) stay
  and now check the RPM's result.
- `rpmlint` runs in CI; release.yml also installs the built RPM in a clean Fedora container and
  runs the repo's tests against the installed paths.

### How the OS image consumes it

- `build.sh` gets one step: download `novrin-vpn-X.Y.Z-1.noarch.rpm` and `novrin-shield-…` from
  the GitHub releases, check each against a SHA-256 pinned in the OS repo
  (`desktop/image/build_files/apps.lock`: name, version, url, sha256), `dnf install` them.
  A checksum mismatch fails the build.
- The OS repo then deletes the moved files and their tests, and removes their CI steps from
  `premerge.yml` (the app repos run them now). It keeps a short smoke test that the installed
  image has the commands, polkit actions, units and widgets in place.
- Updating an app on the laptop = bump `apps.lock` in an OS release. A small helper
  (`tools/bump-app.sh novrin-vpn 1.1.0`) fetches the release and writes the new checksum.
- Order matters: the OS release that drops its copy and installs the RPM must ship the same files
  (byte-identical apart from the new feature and fix), so `bootc upgrade` swaps one for the other
  with no gap. A test in the OS repo diffs the RPM's file list against the list being deleted.

### Novrin Store listing

- Each repo has the `novrin-store` topic and a `novrin-store.json` (name, category "Tools" /
  "Security", tagline, description, icon, accent), so the Store's 15-minute job lists it.
- Listing IDs `novrin-vpn` and `novrin-shield` (new IDs; nothing existing to keep).
- Sources: `linux` → `^novrin-vpn-.*\.noarch\.rpm$` with an `installGuide` link to the repo's
  README section "Installing": "Included in Novrin; updates arrive with system updates." The desktop
  Store then shows "How to install" instead of handing an RPM to a bootc system.
  `android` → `^novrin-vpn-.*\.apk$`, installed and updated by the Store app with its SHA-256 check.
- Icons: each app's own icon (above), the same picture as in the app.

### VPN feature: reconnect to my last country

Today: `novrin-vpn connect nordvpn` with no country takes NordVPN's fastest server; the app already
records `last_provider` and `last_target` in `~/.config/novrin/vpn.conf`; NordVPN's own boot
auto-connect uses whatever was set by hand.

New:
- Setting `reconnect_last=on|off` in `vpn.conf`, default on; shown as a switch "Reconnect to my last
  country" in the widget's settings, with `novrin-vpn reconnect-last on|off` on the CLI.
- **Quick Connect** (the widget's main connect button, and `novrin-vpn connect last`): connects
  the last provider and target. With nothing recorded, or the setting off, it is today's behaviour
  (NordVPN fastest).
- **NordVPN's own auto-connect follows:** after a successful NordVPN connect to a country with the
  setting on, run `nordvpn set autoconnect on <Country>` (runs as the user via the `nordvpn` group;
  no root). Only when NordVPN auto-connect is already enabled: the app never turns it on by itself.
  After a "fastest" connect it is left as it was. A failure to set it is reported as a warning,
  never undoes the connection.
- Surfshark: Quick Connect reconnects the last location (the open Wi-Fi dispatcher already uses
  the last target). There is no Surfshark boot auto-connect to sync.
- `status` gains `reconnect_last=` and `last_label=` so the widget can label the button
  ("Connect to United Kingdom"). For NordVPN the label is `last_target`; for Surfshark connects
  from the location list `last_target` is the shared profile "Surfshark Auto", so the label comes
  from `surfshark_auto` (the location it was last built for).
- Tests (in the repo's `tests/`, with the existing fake `nordvpn`): Quick Connect picks the last
  country; off falls back to fastest; autoconnect is synced only when enabled and only after
  success; an invalid stored target is refused (same `TARGET_RE`).

### Rename fix: `/etc/aevora` → `/etc/novrin` (OS repo)

Found on the laptop: `/etc/aevora/vpn/autoconnect` left behind, no `/etc/novrin`.
Leftovers that can exist: `/etc/aevora/vpn/{autoconnect,killswitch-on}` and
`/etc/aevora/shield-net/open-wifi-public-off`.

- A new oneshot system unit `novrin-etc-rename.service`
  (`ConditionPathExists=/etc/aevora`, `DefaultDependencies=no`, after `local-fs.target`,
  `Before=novrin-vpn-killswitch.service network-pre.target`) runs a small root script. The kill
  switch unit's own `ConditionPathExists=/etc/novrin/vpn/killswitch-on` is checked when its job
  runs, i.e. after the migration, so a migrated kill switch comes back at that same boot.
- **Rule (Claude's call):** a leftover file moves only if its new folder (`/etc/novrin/vpn` or
  `/etc/novrin/shield-net`) does not exist yet. If the new folder exists, the person has changed
  those settings since the rename (turning the kill switch off or clearing auto-connect only
  touches the new folder), so the old file is stale: it is logged and removed, never moved. This
  stops a kill switch that was switched off from coming back on its own.
  Known limit (found in review, 13 Dec): turning the kill switch or open Wi-Fi auto-connect off
  only touches /etc when the new file already exists, so an off choice made between Release 24
  and the fix leaves no trace and would come back once. Accepted: a root boot script cannot see it
  without reading home folders; the Chuwi's state matches its leftover.
- `autoconnect` is checked with the dispatcher's own rules (provider nordvpn|surfshark, target
  matching `TARGET_RE`) before moving; invalid content is logged and left in place.
  `killswitch-on` and `open-wifi-public-off` are empty flag files: moved as they are.
- Moved files are root-owned 0644; `/etc/aevora` is removed once empty.
- Tests (temp root, like the existing ones): old files with no new folder are moved; an existing
  new folder means old files are removed, not moved; invalid `autoconnect` is not moved; running
  twice changes nothing.
- On the laptop this restores the open Wi-Fi auto-connect choice (UK) after the next upgrade.

### Android

Both apps: Kotlin, Jetpack Compose, Material 3, compileSdk 35, minSdk 29 (Android 10; both devices
are far newer), application IDs `org.novrin.vpn` and `org.novrin.shield` (matching
`org.novrin.store`), one signing key per app kept as a GitHub Actions secret (the user creates it;
never committed). CI builds and tests on every push; a tag builds the signed release APK
`novrin-vpn-X.Y.Z.apk` onto the GitHub release. Phone and tablet use the same APK with an adaptive
layout (list/detail side by side on the tablet).

**Novrin VPN for Android: what it can and cannot be**
- NordVPN offers no public interface for another app to connect it, choose a country, or read its
  state, and no supported way to get its WireGuard settings. So for NordVPN the app only opens the
  official NordVPN app. Doing more would mean an unofficial API and the user's account token:
  ruled out (anti-goal).
- Surfshark officially offers WireGuard config files. The Android app is a real VPN for Surfshark:
  it uses Android's `VpnService` through the WireGuard tunnel library
  (`com.wireguard.android:tunnel`, Apache-2.0). As on the desktop, one imported config gives the
  account key, and Surfshark's public server list gives every location, so the user picks a country
  from a list.
- Features: import one Surfshark `.conf` (file picker; key stored with Android Keystore-backed
  encryption, never logged), location list with search, Connect / Disconnect, "Reconnect to my last
  country" (the same feature: Quick Connect and the app's always-on start use the last location),
  a Quick Settings tile, and a shortcut to Android's own always-on VPN and "block connections
  without VPN" (Android's kill switch; an app cannot turn these on itself, it can open the page).
  A "Open NordVPN" card when NordVPN is installed.
- Honest limit: if the user only uses NordVPN on the phone, this app adds little beyond a shortcut.

**Novrin Shield for Android: a security check-up, not an antivirus**
- Android does not let an app scan other apps' data or run a system firewall. So Shield on Android
  is a check-up with a score, like the desktop's `novrin-shield-net score`:
  screen lock set; security patch age; developer options and USB debugging; apps allowed to install
  other apps; apps with an accessibility service or device admin (the usual abuse routes); apps
  holding risky permissions (SMS, call log, location in background, camera/mic) with a tap to their
  settings page; Private DNS on (offers Quad9 `dns.quad9.net`, same as the desktop); a notice when
  the phone joins an open Wi-Fi network (with a tap to Novrin VPN).
- Each check explains itself and links to the Android settings page that fixes it. The app never
  says "virus" or "protected"; the wording is "check-up".
- Listing installed apps needs `QUERY_ALL_PACKAGES`, fine outside Google Play.

### Build order (each step its own reviewed, CI-green PR; the user approves each)

1. OS repo: the rename fix (`novrin-etc-rename.service`), as a normal Novrin release.
2. Create `novrin-vpn` (user's yes first): history-preserving move, tests green in its CI, RPM
   build, `v1.0.0` release identical in behaviour to today.
3. Same for `novrin-shield`.
4. OS repo release: install both RPMs via `apps.lock`, delete the moved code, file-list parity test.
   The user upgrades and checks the laptop (VPN status, kill switch, Shield score, scans).
5. VPN `v1.1.0`: reconnect to my last country; OS release bumps `apps.lock`.
6. Store listings (topic + `novrin-store.json`).
7. Android Shield (smaller, no VPN service), then Android VPN.

## Calls made by Claude (check these)

- Android code lives in each app's repo (`android/`), not in `novrin-android`.
- Android app IDs `org.novrin.vpn` / `org.novrin.shield`; minSdk 29.
- RPM pinned by SHA-256 in an OS-repo lock file, not fetched from a dnf repository.
- NordVPN auto-connect is synced only when it is already enabled.
- Novrin-specific defaults (default zone, usbguard disabled, NordVPN install and its group) stay in
  the OS build.
- Coloured status icons stay in the OS themes; the apps carry their own app icon.
- The `/etc` rename migration lives in the OS, with the "new folder exists means stale" rule.
- Licence: MIT for both repos, "Copyright (c) 2026 Bamidele Efunnuga", as in novrin-chat (the user's choice, 13 Dec 2026).

## Left to the builder

The exact spec file, systemd preset names, the filter-repo path list, the widget's switch placement
and copy, Compose screen structure, test fixtures for the Android checks.

# Changelog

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

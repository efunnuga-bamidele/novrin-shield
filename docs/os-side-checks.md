# Checks that stay in the OS repository

These test cases came from the Novrin OS repository's `tools/tests/` with the rest of the suites.
They check how the OS image installs, places and configures Novrin Shield, not the app itself, so
they were removed from this repository's copies when it was extracted. The OS repository keeps them
(Plan 4 points them at the installed RPM instead of `desktop/shell/runtime/`).

## From `tools/tests/test-novrin-shield-net.sh`

- `build.sh asserts the home zone's ports and ssh, no public ports, and Domains=~.`
- `dns opportunistic and the image default route every lookup without its own domain (~.) to Quad9`:
  the image default part (`Domains=~.` in `systemd/novrin-dns.resolved.conf`, which stays in the
  OS); the drop-in part stays here as `dns opportunistic routes every lookup without its own domain
  (~.) to Quad9`.
- The DNS and score cases read the OS's `systemd/novrin-dns.resolved.conf` and
  `systemd/novrin-hardening.sysctl.conf`; here they use copies of those files' settings written by
  the test, so the OS repository should check that its files still match what the app expects.

## From `tools/tests/test-usb-notify.sh`

- `build.sh installs the notifier and enables it for everyone`
- `wheel may list and watch USB devices but not change them (IPC access control file)`
  (`usbguard/IPCAccessControl-wheel` and the usbguard daemon.conf edits stay in the OS)

## From `tools/tests/test-shield-plasmoid.sh`

- `kit: org.novrin.vpn's copy is identical` (the comparison with VPN's kit; skipped when absent)
- `build.sh: asserts the kit is installed`
- `tray: shown on new desktops and added for existing users` (`layouts/signature.js`,
  `layouts/classic.js`, `plasma-updates/aevora-2026-12-shield.js`)
- `build.sh: install_plasmoid org.novrin.shield`
- `build.sh: in the installed-tree comparison loop`
- `build.sh: installs org.novrin.shield.desktop`
- `build.sh: asserts the metadata id, the notification area key and the tray update`
- `R21: KWin gives the plasmawindowed window titled with the plasmoid's name the org.novrin.shield entry (dock icon and name)`
- `R21: build.sh installs the window rules as /etc/xdg/kwinrulesrc and checks them`

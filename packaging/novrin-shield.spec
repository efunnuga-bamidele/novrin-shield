# Version comes from the VERSION file: scripts/build-rpm.sh passes --define "pkg_version X.Y.Z" and
# makes Source0 with git archive.
%{!?pkg_version:%{error:build with scripts/build-rpm.sh, which passes --define "pkg_version X.Y.Z"}}
%global plasmoiddir %{_datadir}/plasma/plasmoids/org.novrin.shield

Name:           novrin-shield
Version:        %{pkg_version}
Release:        1
Summary:        Security score, virus scans, firewall, encrypted DNS and USB protection
License:        MIT
URL:            https://github.com/efunnuga-bamidele/novrin-shield
Source0:        %{name}-%{version}.tar.gz
BuildArch:      noarch

BuildRequires:  systemd-rpm-macros
%{?systemd_requires}
# What the commands, the root helper, the dispatcher, the USB notifier, the user units and the
# widget run (Fedora 45 package names).
Requires:       bash
Requires:       clamav
Requires:       clamav-freshclam
Requires:       clamd
Requires:       coreutils
Requires:       findutils
Requires:       firewalld
Requires:       gawk
Requires:       grep
Requires:       /usr/bin/notify-send
Requires:       libselinux-utils
Requires:       NetworkManager
Requires:       plasma-workspace
Requires:       plasma5support
Requires:       polkit
Requires:       sed
Requires:       systemd
Requires:       systemd-resolved
Requires:       usbguard
Requires:       util-linux-core
# Only the security score's Secure Boot check uses it, and reports "unknown" without it.
Recommends:     mokutil

%description
Security for Novrin in one place: a Plasma system tray widget that also opens
as a window from the Start menu, and the novrin-shield commands it runs. It
shows a security score, runs ClamAV virus scans as the signed-in person (a
weekly quick scan, and optional real-time scans of new downloads) with a
quarantine, switches between a home and a strict public firewall zone, sets
encrypted DNS, and turns on USB protection with a notification that offers
to allow a newly blocked device. Changes run as root behind polkit.

%prep
%setup -q

%build
# Nothing to build: shell scripts, QML and data files.

%install
install -D -m 0755 linux/bin/novrin-shield %{buildroot}%{_bindir}/novrin-shield
install -D -m 0755 linux/libexec/novrin-shield-net %{buildroot}%{_libexecdir}/novrin-shield-net
ln -s %{_libexecdir}/novrin-shield-net %{buildroot}%{_bindir}/novrin-shield-net
install -D -m 0755 linux/libexec/novrin-usb-notify %{buildroot}%{_libexecdir}/novrin/novrin-usb-notify
install -D -m 0755 linux/networkmanager/60-novrin-open-wifi %{buildroot}%{_prefix}/lib/NetworkManager/dispatcher.d/60-novrin-open-wifi
install -D -m 0644 linux/polkit/org.novrin.shield-net.policy %{buildroot}%{_datadir}/polkit-1/actions/org.novrin.shield-net.policy
install -D -m 0644 linux/polkit/49-novrin-shield-net.rules %{buildroot}%{_datadir}/polkit-1/rules.d/49-novrin-shield-net.rules
install -D -m 0644 linux/firewalld/novrin-home.xml %{buildroot}%{_prefix}/lib/firewalld/zones/novrin-home.xml
install -D -m 0644 linux/firewalld/novrin-public.xml %{buildroot}%{_prefix}/lib/firewalld/zones/novrin-public.xml
install -D -m 0644 linux/systemd/novrin-clamav.tmpfiles.conf %{buildroot}%{_tmpfilesdir}/novrin-clamav.conf
install -D -m 0644 linux/systemd/novrin-clamav-freshclam-once.timer.conf %{buildroot}%{_unitdir}/clamav-freshclam-once.timer.d/novrin.conf
install -D -m 0644 linux/systemd/novrin-shield-realtime.path %{buildroot}%{_userunitdir}/novrin-shield-realtime.path
install -D -m 0644 linux/systemd/novrin-shield-realtime.service %{buildroot}%{_userunitdir}/novrin-shield-realtime.service
install -D -m 0644 linux/systemd/novrin-shield-scan.service %{buildroot}%{_userunitdir}/novrin-shield-scan.service
install -D -m 0644 linux/systemd/novrin-shield-scan.timer %{buildroot}%{_userunitdir}/novrin-shield-scan.timer
install -D -m 0644 linux/systemd/novrin-usb-notify.service %{buildroot}%{_userunitdir}/novrin-usb-notify.service
install -D -m 0644 packaging/80-novrin-shield.preset %{buildroot}%{_userpresetdir}/80-novrin-shield.preset
install -D -m 0644 linux/applications/org.novrin.shield.desktop %{buildroot}%{_datadir}/applications/org.novrin.shield.desktop
install -D -m 0644 linux/icons/hicolor/scalable/apps/org.novrin.shield.svg %{buildroot}%{_datadir}/icons/hicolor/scalable/apps/org.novrin.shield.svg
install -D -m 0644 linux/icons/hicolor/256x256/apps/org.novrin.shield.png %{buildroot}%{_datadir}/icons/hicolor/256x256/apps/org.novrin.shield.png
# Every file of the widget's tree, as the OS image's install_plasmoid does. A new file not listed
# in %%files stops the build (installed but unpackaged).
find linux/plasmoid/org.novrin.shield -type f -print0 | while IFS= read -r -d '' src; do
    install -D -m 0644 "${src}" "%{buildroot}%{plasmoiddir}/${src#linux/plasmoid/org.novrin.shield/}"
done

# Enabled for every user through the user preset, as the OS image's "systemctl --global enable"
# did. Real-time protection stays off until "novrin-shield realtime on". ClamAV's own units
# (clamav-freshclam-once.timer, clamav-freshclam.service) and usbguard.service are left to the OS.
%post
%systemd_user_post novrin-usb-notify.service novrin-shield-scan.timer

%preun
%systemd_user_preun novrin-usb-notify.service novrin-shield-scan.timer

%postun
# No restart on upgrade: each person's units pick up the new files at their next login or run.
%systemd_user_postun novrin-usb-notify.service novrin-shield-scan.timer

%files
%license LICENSE
%doc README.md CHANGELOG.md
%{_bindir}/novrin-shield
%{_bindir}/novrin-shield-net
%{_libexecdir}/novrin-shield-net
%dir %{_libexecdir}/novrin
%{_libexecdir}/novrin/novrin-usb-notify
%{_prefix}/lib/NetworkManager/dispatcher.d/60-novrin-open-wifi
%{_datadir}/polkit-1/actions/org.novrin.shield-net.policy
%{_datadir}/polkit-1/rules.d/49-novrin-shield-net.rules
%{_prefix}/lib/firewalld/zones/novrin-home.xml
%{_prefix}/lib/firewalld/zones/novrin-public.xml
%{_tmpfilesdir}/novrin-clamav.conf
%dir %{_unitdir}/clamav-freshclam-once.timer.d
%{_unitdir}/clamav-freshclam-once.timer.d/novrin.conf
%{_userunitdir}/novrin-shield-realtime.path
%{_userunitdir}/novrin-shield-realtime.service
%{_userunitdir}/novrin-shield-scan.service
%{_userunitdir}/novrin-shield-scan.timer
%{_userunitdir}/novrin-usb-notify.service
%{_userpresetdir}/80-novrin-shield.preset
%{_datadir}/applications/org.novrin.shield.desktop
%{_datadir}/icons/hicolor/scalable/apps/org.novrin.shield.svg
%{_datadir}/icons/hicolor/256x256/apps/org.novrin.shield.png
%dir %{plasmoiddir}
%dir %{plasmoiddir}/contents
%dir %{plasmoiddir}/contents/ui
%dir %{plasmoiddir}/contents/ui/kit
%dir %{plasmoiddir}/contents/images
%{plasmoiddir}/metadata.json
%{plasmoiddir}/contents/ui/FullView.qml
%{plasmoiddir}/contents/ui/main.qml
%{plasmoiddir}/contents/ui/kit/Fill.qml
%{plasmoiddir}/contents/ui/kit/GlassTile.qml
%{plasmoiddir}/contents/ui/kit/HeroCard.qml
%{plasmoiddir}/contents/ui/kit/NovrinBackdrop.qml
%{plasmoiddir}/contents/ui/kit/NovrinSwitch.qml
%{plasmoiddir}/contents/ui/kit/RoundAction.qml
%{plasmoiddir}/contents/ui/kit/ScoreRing.qml
%{plasmoiddir}/contents/ui/kit/StatusDot.qml
%{plasmoiddir}/contents/ui/kit/Tokens.qml
%{plasmoiddir}/contents/images/emblem-boot.svg
%{plasmoiddir}/contents/images/emblem-confinement.svg
%{plasmoiddir}/contents/images/emblem-disk-encryption.svg
%{plasmoiddir}/contents/images/emblem-dns.svg
%{plasmoiddir}/contents/images/emblem-firewall.svg
%{plasmoiddir}/contents/images/emblem-hardening.svg
%{plasmoiddir}/contents/images/emblem-ports.svg
%{plasmoiddir}/contents/images/emblem-scan.svg
%{plasmoiddir}/contents/images/emblem-shield.svg
%{plasmoiddir}/contents/images/emblem-updates.svg
%{plasmoiddir}/contents/images/emblem-usb.svg

%changelog
* Tue Dec 22 2026 Bamidele Efunnuga <bamideleefunnuga9@gmail.com> - 1.4.0-1
- No Linux change; the Mac app is rebuilt in native Swift

* Mon Dec 21 2026 Bamidele Efunnuga <bamideleefunnuga9@gmail.com> - 1.3.0-1
- Novrin Shield for Mac (Apple Silicon and Intel)

* Mon Dec 14 2026 Bamidele Efunnuga <bamideleefunnuga9@gmail.com> - 1.2.0-1
- New look for the widget: a check-up with a moving active tile, a score ring, glass tiles, a settings sheet
- Plain wording throughout; keyboard reach; a compact tray popup

* Mon Dec 14 2026 Bamidele Efunnuga <bamideleefunnuga9@gmail.com> - 1.1.1-1
- Downloads scan waits for downloads to finish, skips when nothing is new, and is capped in memory

* Sun Dec 13 2026 Bamidele Efunnuga <bamideleefunnuga9@gmail.com> - 1.1.0-1
- No Linux change; the version follows the Android app

* Sun Dec 13 2026 Bamidele Efunnuga <bamideleefunnuga9@gmail.com> - 1.0.1-1
- App icon: the Novrin Shield shield with a check mark, used by the Start menu entry and the dock

* Sun Dec 13 2026 Bamidele Efunnuga <bamideleefunnuga9@gmail.com> - 1.0.0-1
- First package: the files the Novrin OS image installs, at the same paths

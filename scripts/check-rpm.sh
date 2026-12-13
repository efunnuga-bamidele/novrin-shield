#!/usr/bin/bash
# Check a built RPM (CI, in a Fedora container, as root): rpmlint without errors, exactly the files,
# modes and symbolic links of packaging/files-expected.txt, installs with its dependencies, the
# commands and units it relies on are there afterwards, and its two user units are enabled for
# every user by %post through the user preset.
# usage: scripts/check-rpm.sh dist/novrin-shield-X.Y.Z-1.noarch.rpm
set -euo pipefail
cd "$(dirname "$0")/.."
rpm="${1:?usage: scripts/check-rpm.sh RPM}"

echo "== rpmlint (errors fail, warnings are printed)"
rpmlint "${rpm}"

echo "== files, modes and links against packaging/files-expected.txt (directories not listed)"
# rpm --dump: path size mtime digest mode owner group isconfig isdoc rdev symlink. A regular file
# is "MODE PATH"; a symbolic link is "link PATH -> TARGET", so a changed target fails too.
rpm -qp --dump "${rpm}" | while read -r path _ _ _ mode _ _ _ _ _ target; do
    case "${mode}" in
        0100*) printf '%04o %s\n' "$((8#${mode} & 8#7777))" "${path}" ;;
        0120*) printf 'link %s -> %s\n' "${path}" "${target}" ;;
    esac
done | LC_ALL=C sort -k2 > dist/files-actual.txt
if ! diff -u packaging/files-expected.txt dist/files-actual.txt; then
    echo "the RPM's files differ from packaging/files-expected.txt (diff above)" >&2
    exit 1
fi

echo "== dnf install"
dnf -y install "./${rpm}"

echo "== commands and files the package relies on"
for cmd in bash timeout mktemp stat realpath od paste nice ionice awk sed grep find notify-send \
        pkexec firewall-cmd nmcli resolvectl systemctl usbguard getenforce clamscan clamdscan \
        freshclam plasmawindowed novrin-shield novrin-shield-net; do
    command -v "${cmd}" >/dev/null || { echo "missing after install: ${cmd}" >&2; exit 1; }
done
[[ -f /usr/lib64/qt6/qml/org/kde/plasma/plasma5support/qmldir || -f /usr/lib/qt6/qml/org/kde/plasma/plasma5support/qmldir ]] \
    || { echo "missing after install: QML module org.kde.plasma.plasma5support" >&2; exit 1; }
# The drop-in's timer, the unit "novrin-shield" asks about, and the tmpfiles line's owner.
for f in /usr/lib/systemd/system/clamav-freshclam-once.timer /usr/lib/systemd/system/clamd@.service \
        /usr/lib/systemd/system/usbguard.service /usr/lib/systemd/system/systemd-resolved.service; do
    [[ -f "${f}" ]] || { echo "missing after install: ${f}" >&2; exit 1; }
done
getent passwd clamupdate >/dev/null || { echo "missing after install: user clamupdate (tmpfiles)" >&2; exit 1; }

echo "== user units enabled for every user by %post through the user preset"
# No fallback: the image relies on the package's own %post to enable them, where the OS used
# "systemctl --global enable" (and checked the plasma-workspace.target link).
for unit in novrin-usb-notify.service novrin-shield-scan.timer; do
    state="$(systemctl --global is-enabled "${unit}" 2>&1)" || true
    [[ "${state}" == enabled ]] \
        || { echo "${unit} is ${state} after dnf install, not enabled: check %post and the user preset" >&2; exit 1; }
    echo "${unit}: ${state}"
done
for link in /etc/systemd/user/plasma-workspace.target.wants/novrin-usb-notify.service \
        /etc/systemd/user/timers.target.wants/novrin-shield-scan.timer; do
    [[ -L "${link}" ]] || { echo "missing after install: ${link}" >&2; exit 1; }
done

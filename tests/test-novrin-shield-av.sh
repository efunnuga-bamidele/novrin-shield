#!/usr/bin/env bash
# Acceptance cases for novrin-shield's antivirus commands, in a throwaway HOME with stand-ins for
# clamscan, clamdscan, notify-send, systemctl, nice and ionice. The stand-in scanners report an
# EICAR test string as a threat, a file they cannot read as ClamAV does ("path: Access denied.
# ERROR", exit 2), and only ever read files inside this test's own folder.
# Usage: bash tests/test-novrin-shield-av.sh [path-to-novrin-shield]
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
SCRIPT="${1:-${HERE}/../linux/bin/novrin-shield}"
WORK="$(mktemp -d)"
trap 'chmod -R u+rwx "${WORK}" 2>/dev/null; rm -rf "${WORK}"' EXIT
pass=0; fail=0
result() {  # result DESCRIPTION STATUS
    if [[ "$2" -eq 0 ]]; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi
}
mkdir -p "${WORK}/bin" "${WORK}/home" "${WORK}/db"
LOG="${WORK}/calls.log"
fake() {  # fake NAME < body: a stand-in that logs its arguments, then runs the body
    { echo '#!/usr/bin/bash'; echo "echo \"$1 \$*\" >> \"\${CALLS}\""; cat; } > "${WORK}/bin/$1"
    chmod +x "${WORK}/bin/$1"
}
cat > "${WORK}/scanner" <<'BODY'
[[ "$1" == --version ]] && { echo "ClamAV 1.4.1/27480/Wed Dec 10 09:00:00 2026"; exit 0; }
[[ -f "${WORK}/oom" ]] && kill -9 $$  # killed before it reports, as the scan units' memory limit would
[[ -f "${WORK}/slow" ]] && sleep 2  # a scan that takes a while
found=0; n=0; errors=0
for arg in "$@"; do
    [[ "${arg}" == "${WORK}"/* ]] || continue
    while IFS= read -r -d "" f; do
        if [[ ! -r "${f}" ]]; then echo "${f}: Access denied. ERROR"; errors=$((errors+1)); continue; fi
        n=$((n+1))
        if grep -q "EICAR-STANDARD-ANTIVIRUS-TEST-FILE" "${f}" 2>/dev/null; then
            echo "${f}: Eicar-Test-Signature FOUND"; found=$((found+1))
        fi
    done < <(find "${arg}" -type f -print0)
done
[[ -f "${WORK}/slow-late" ]] && { touch "${WORK}/read-done"; sleep 2; }  # files read, not finished yet
[[ -f "${WORK}/extra-found" ]] && cat "${WORK}/extra-found"  # a verdict line a test plants
[[ -f "${WORK}/oom-late" ]] && kill -9 $$  # killed after its verdicts, before it finished
printf "\n----------- SCAN SUMMARY -----------\nScanned files: %s\nInfected files: %s\n" "${n}" "${found}"
(( found == 0 )) || exit 1
(( errors == 0 )) || exit 2
BODY
fake clamscan < "${WORK}/scanner"
fake clamdscan < "${WORK}/scanner"
fake notify-send <<< 'exit 0'
fake nice <<'BODY'
[[ "$1" == -n ]] && shift 2
exec "$@"
BODY
fake ionice <<'BODY'
[[ "$1" == -c* ]] && { [[ "$1" == -c ]] && shift 2 || shift; }
exec "$@"
BODY
fake systemctl <<'BODY'
case "$*" in
    "is-active --quiet clamd@scan.service") [[ -e "${WORK}/clamd-running" ]] ;;
    "--user is-enabled novrin-shield-scan.timer") echo enabled ;;
    "--user is-enabled "*) echo disabled; exit 1 ;;
    *) exit 0 ;;
esac
BODY
export PATH="${WORK}/bin:${PATH}" HOME="${WORK}/home" CALLS="${LOG}" WORK
export NOVRIN_SHIELD_DB_DIR="${WORK}/db"
unset XDG_STATE_HOME XDG_DATA_HOME TMPDIR
shield() { bash "${SCRIPT}" "$@"; }
STATE="${HOME}/.local/state/novrin-shield"
Q="${HOME}/.local/share/novrin-shield/quarantine"
EICAR="X5O!P%@AP[4\\PZX54(P^)7CC)7}\$EICAR-STANDARD-ANTIVIRUS-TEST-FILE!\$H+H*"
mkdir -p "${HOME}/Downloads" "${HOME}/Desktop" "${HOME}/Documents"

# --- av-status ----------------------------------------------------------------------------
touch -d '2026-12-09 08:00:00 UTC' "${WORK}/db/daily.cld"
out="$(shield av-status)"
missing=""
for key in engine engine_version signatures signatures_updated signatures_age_days clamd last_scan \
    last_scan_result quarantine_count realtime scheduled_scan; do
    grep -q "^${key}=" <<< "${out}" || missing+=" ${key}"
done
if [[ -z "${missing}" ]]; then rc=0; else rc=1; fi; result "av-status prints every key (missing:${missing:- none})" "${rc}"
grep -qx 'engine=installed' <<< "${out}" && grep -qx 'engine_version=ClamAV 1.4.1' <<< "${out}"
result "av-status reports the engine and its version" $?
grep -qx 'signatures_updated=2026-12-09T08:00:00Z' <<< "${out}" && grep -qE '^signatures_age_days=[0-9]+$' <<< "${out}"
result "av-status dates the signatures from the newest database file" $?
grep -qx 'last_scan_result=none' <<< "${out}" && grep -qx 'quarantine_count=0' <<< "${out}"
result "av-status before any scan: no result, empty quarantine" $?
grep -qx 'realtime=off' <<< "${out}" && grep -qx 'scheduled_scan=on' <<< "${out}"
result "av-status reads real-time and weekly scan from their user units" $?

# --- a clean file stays where it is ---------------------------------------------------------
echo "my notes" > "${HOME}/Documents/notes.txt"
: > "${LOG}"
shield scan "${HOME}/Documents/notes.txt" >/dev/null; rc=$?
if [[ "${rc}" -eq 0 && -f "${HOME}/Documents/notes.txt" ]]; then rc=0; else rc=1; fi; result "a clean file: exit 0 and left in place" "${rc}"
grep -qx 'result=clean' "${STATE}/last-scan"; result "a clean scan writes result=clean to the summary" $?
! grep -q '^notify-send' "${LOG}"; result "a clean scan sends no notification" $?
grep -q "^nice -n 19 ionice -c3 clamscan .*${HOME}/Documents/notes.txt" "${LOG}"
result "the scan runs as nice -n 19 ionice -c3 clamscan" $?
if [[ -s "${STATE}/last-scan.log" ]]; then rc=0; else rc=1; fi; result "the scan writes a log" "${rc}"

# --- a threat moves to quarantine -----------------------------------------------------------
printf '%s' "${EICAR}" > "${HOME}/Downloads/eicar.com"
chmod 0640 "${HOME}/Downloads/eicar.com"
: > "${LOG}"
shield scan "${HOME}/Downloads" >/dev/null; rc=$?
if [[ "${rc}" -eq 1 ]]; then rc=0; else rc=1; fi; result "a threat found: exit 1" "${rc}"
if [[ ! -e "${HOME}/Downloads/eicar.com" ]]; then rc=0; else rc=1; fi; result "the infected file is gone from Downloads" "${rc}"
metas=("${Q}"/*.meta)
if [[ ${#metas[@]} -eq 1 && -f "${metas[0]}" ]]; then rc=0; else rc=1; fi; result "one quarantine entry with metadata" "${rc}"
ID1="$(basename "${metas[0]}" .meta)"
grep -qx "path=${HOME}/Downloads/eicar.com" "${metas[0]}" && grep -qx 'threat=Eicar-Test-Signature' "${metas[0]}" \
    && grep -qE '^date=[0-9]{4}-[0-9]{2}-[0-9]{2}T' "${metas[0]}"
result "metadata has the original path, threat name and date" $?
if [[ "$(stat -c %a "${Q}/${ID1}.quarantined")" == 0 && "$(stat -c %a "${Q}")" == 700 ]]; then rc=0; else rc=1; fi
result "the quarantined file is renamed, mode 000, in a 0700 folder" "${rc}"
grep -q '^notify-send --app-name=Novrin Shield ' "${LOG}"; result "a threat found sends a Novrin Shield notification" $?
grep -qx 'result=infected' "${STATE}/last-scan" && grep -qx 'quarantined=1' "${STATE}/last-scan"
result "the summary records the threat and the quarantine" $?
out="$(shield av-status)"
grep -qx 'quarantine_count=1' <<< "${out}" && grep -qx 'last_scan_result=infected' <<< "${out}"
result "av-status shows the quarantine count and last result" $?
shield quarantine list | grep -qP "^${ID1}\t.*\tEicar-Test-Signature\t${HOME}/Downloads/eicar.com$"
result "quarantine list shows id, threat and original path" $?

# --- restore --------------------------------------------------------------------------------
shield quarantine restore "${ID1}" >/dev/null; rc=$?
if [[ "${rc}" -eq 0 && "$(cat "${HOME}/Downloads/eicar.com")" == "${EICAR}" ]]; then rc=0; else rc=1; fi
result "restore puts the file back with its content" "${rc}"
if [[ "$(stat -c %a "${HOME}/Downloads/eicar.com")" == 640 && ! -e "${Q}/${ID1}.meta" ]]; then rc=0; else rc=1; fi
result "restore brings back the file's mode and empties the entry" "${rc}"

# --- delete ---------------------------------------------------------------------------------
printf '%s' "${EICAR}" > "${HOME}/Desktop/second.com"
shield scan "${HOME}/Downloads" >/dev/null
shield scan "${HOME}/Desktop" >/dev/null
mapfile -t ids < <(shield quarantine list | cut -f1)
if [[ ${#ids[@]} -eq 2 ]]; then rc=0; else rc=1; fi; result "two entries in quarantine" "${rc}"
shield quarantine delete >/dev/null 2>&1; rc=$?
if [[ "${rc}" -ne 0 && "$(shield quarantine list | wc -l)" -eq 2 ]]; then rc=0; else rc=1; fi; result "delete without an id refuses and removes nothing" "${rc}"
shield quarantine delete '../quarantine' >/dev/null 2>&1; rc=$?
if [[ "${rc}" -ne 0 && -d "${Q}" && "$(shield quarantine list | wc -l)" -eq 2 ]]; then rc=0; else rc=1; fi
result "delete refuses an id that is not an entry" "${rc}"
shield quarantine delete "${ids[0]}" >/dev/null; rc=$?
if [[ "${rc}" -eq 0 && ! -e "${Q}/${ids[0]}.quarantined" && ! -e "${Q}/${ids[0]}.meta" ]]; then rc=0; else rc=1; fi
result "delete ID removes that entry" "${rc}"
if [[ -f "${Q}/${ids[1]}.quarantined" && -f "${Q}/${ids[1]}.meta" ]]; then rc=0; else rc=1; fi; result "delete ID leaves the other entry" "${rc}"
printf 'mine' > "${WORK}/occupied"
path="$(sed -n 's/^path=//p' "${Q}/${ids[1]}.meta")"
cp "${WORK}/occupied" "${path}"
shield quarantine restore "${ids[1]}" >/dev/null 2>&1; rc=$?
if [[ "${rc}" -ne 0 && "$(cat "${path}")" == mine && -f "${Q}/${ids[1]}.meta" ]]; then rc=0; else rc=1; fi
result "restore will not overwrite a file now at the original path" "${rc}"
rm -f "${path}"

# --- quick and full scans -------------------------------------------------------------------
: > "${LOG}"
shield scan quick >/dev/null
line="$(grep '^nice .*clamscan' "${LOG}")"
if [[ "${line}" == *" ${HOME}/Downloads"* && "${line}" == *" ${HOME}/Desktop"* && "${line}" == *" ${HOME}/Documents"* \
    && "${line}" == *" /tmp"* ]]; then rc=0; else rc=1; fi
result "quick scans Downloads, Desktop, Documents and /tmp" "${rc}"
grep -qx 'kind=quick' "${STATE}/last-scan"; result "the summary names the quick scan" $?
: > "${LOG}"
shield scan full >/dev/null
grep -q "^nice -n 19 ionice -c3 clamscan .* -- ${HOME}$" "${LOG}"; result "full scans the home folder" $?

# --- clamd running: clamdscan ---------------------------------------------------------------
touch "${WORK}/clamd-running"; : > "${LOG}"
shield scan "${HOME}/Documents" >/dev/null
grep -q '^nice -n 19 ionice -c3 clamdscan --fdpass ' "${LOG}" && ! grep -q '^clamscan ' "${LOG}"
result "with clamd running, the scan uses clamdscan --fdpass at low priority" $?
rm -f "${WORK}/clamd-running"

# --- real-time ------------------------------------------------------------------------------
: > "${LOG}"
shield realtime on; rc1=$?
shield realtime off; rc2=$?
[[ "${rc1}" -eq 0 && "${rc2}" -eq 0 ]] \
    && grep -qx 'systemctl --user enable --now novrin-shield-realtime.path' "${LOG}" \
    && grep -qx 'systemctl --user disable --now novrin-shield-realtime.path' "${LOG}"
result "realtime on|off enables and disables the user path unit" $?
! shield realtime maybe >/dev/null 2>&1; result "realtime refuses anything but on or off" $?

rm -rf "${HOME}/Downloads"; mkdir -p "${HOME}/Downloads"
echo old > "${HOME}/Downloads/old.txt"
sleep 1; mkdir -p "${STATE}"; touch "${STATE}/realtime.stamp"; sleep 1
printf '%s' "${EICAR}" > "${HOME}/Downloads/new.exe"
printf '%s' "${EICAR}" > "${HOME}/Downloads/still.part"
before="$(shield quarantine list | wc -l)"
: > "${LOG}"
shield scan-new >/dev/null
if [[ ! -e "${HOME}/Downloads/new.exe" && "$(shield quarantine list | wc -l)" -eq $((before + 1)) ]]; then rc=0; else rc=1; fi
result "scan-new quarantines a new infected download" "${rc}"
grep -q '^notify-send --app-name=Novrin Shield ' "${LOG}"; result "scan-new notifies about it" $?
line="$(grep '^nice .*clamscan' "${LOG}")"
if [[ "${line}" != *old.txt* && "${line}" != *still.part* ]]; then rc=0; else rc=1; fi; result "scan-new skips old files and partial downloads" "${rc}"
grep -q '^nice -n 19 ionice -c3 clamscan ' "${LOG}"; result "scan-new scans at low priority" $?
: > "${LOG}"
shield scan-new >/dev/null
! grep -q 'clamscan' "${LOG}"; result "scan-new with nothing new runs no scan" $?

# --- a restored file is not quarantined again by real-time protection -------------------------
rid="$(shield quarantine list | awk -F'\t' -v p="${HOME}/Downloads/new.exe" '$4 == p {print $1}')"
shield quarantine restore "${rid}" >/dev/null
grep -qP "^\d+\t\d+\t${HOME}/Downloads/new.exe$" "${STATE}/allowlist"
result "restore records the path, size and mtime in the allowlist" $?
: > "${LOG}"
shield scan-new >/dev/null
[[ -f "${HOME}/Downloads/new.exe" ]] && ! grep -q 'clamscan' "${LOG}"
result "scan-new skips a restored file while its size and mtime are unchanged" $?
sleep 1; printf '%s' "${EICAR}" >> "${HOME}/Downloads/new.exe"
: > "${LOG}"
shield scan-new >/dev/null
[[ ! -e "${HOME}/Downloads/new.exe" ]] && grep -q "clamscan .*${HOME}/Downloads/new.exe" "${LOG}"
result "scan-new scans a restored file again once it is modified" $?

# --- real-time scans only what is new and finished ------------------------------------------
rm -rf "${HOME}/Downloads"; mkdir -p "${HOME}/Downloads"
mkdir -p "${STATE}"; touch "${STATE}/realtime.stamp"; sleep 1
echo "clean" > "${HOME}/Downloads/report.pdf"
shield scan-new >/dev/null
touch -d '-1 hour' "${STATE}/realtime.stamp"  # listed again as changed since the last run
: > "${LOG}"
shield scan-new >/dev/null
! grep -q 'clamscan' "${LOG}"; result "scan-new does not scan again a file scanned as it is now" $?

# Firefox at a download's start: an empty placeholder and the .part file it is written to.
: > "${HOME}/Downloads/setup.exe"
printf '%s' "${EICAR}" > "${HOME}/Downloads/setup.exe.part"
: > "${LOG}"
shield scan-new >/dev/null
! grep -q 'clamscan' "${LOG}"; result "scan-new starts no scanner for a download just begun (empty placeholder, .part)" $?

# The download finishes while scan-new waits for Downloads to be quiet: scanned in that same run.
rm -f "${HOME}/Downloads/setup.exe" "${HOME}/Downloads/setup.exe.part"
sleep 1; touch "${STATE}/realtime.stamp"; sleep 1
: > "${HOME}/Downloads/setup.exe"
printf '%s' "${EICAR}" > "${HOME}/Downloads/setup.exe.part"
: > "${LOG}"
NOVRIN_SHIELD_QUIET_SECS=2 shield scan-new >/dev/null &
pid=$!
for _ in 1 2 3; do sleep 0.7; echo "more bytes" >> "${HOME}/Downloads/setup.exe.part"; done
mv -f "${HOME}/Downloads/setup.exe.part" "${HOME}/Downloads/setup.exe"
wait "${pid}"
if [[ ! -e "${HOME}/Downloads/setup.exe" ]] && grep -q "clamscan .*${HOME}/Downloads/setup.exe$" "${LOG}" \
    && ! grep -q 'setup.exe.part' "${LOG}"; then rc=0; else rc=1; fi
result "a download finishing while scan-new waits is scanned once complete, never as .part" "${rc}"

# A burst of saves, the next one before Downloads has been quiet for the debounce time: one scan.
sleep 1; touch "${STATE}/realtime.stamp"; sleep 1
echo one > "${HOME}/Downloads/burst-1.txt"
: > "${LOG}"
NOVRIN_SHIELD_QUIET_SECS=2 shield scan-new >/dev/null &
pid=$!
sleep 1; echo two > "${HOME}/Downloads/burst-2.txt"
sleep 1; echo three > "${HOME}/Downloads/burst-3.txt"
wait "${pid}"
line="$(grep '^clamscan ' "${LOG}")"
if [[ "$(grep -c '^clamscan ' "${LOG}")" -eq 1 && "${line}" == *burst-1.txt* && "${line}" == *burst-2.txt* \
    && "${line}" == *burst-3.txt* ]]; then rc=0; else rc=1; fi
result "a burst of new files is one scan, all of them in one scanner run" "${rc}"

# The scanner killed for lack of memory: reported, never a pass, and the files are tried again.
sleep 1; touch "${STATE}/realtime.stamp"; sleep 1
printf '%s' "${EICAR}" > "${HOME}/Downloads/big.iso"
touch "${WORK}/oom"; : > "${LOG}"
err="$(shield scan-new 2>&1 >/dev/null)"; rc=$?
rm -f "${WORK}/oom"
if [[ "${rc}" -eq 2 && "${err}" == *"scan skipped: not enough memory"* ]] && grep -qx 'result=error' "${STATE}/last-realtime" \
    && grep -q '^notify-send .*Scan skipped: not enough memory' "${LOG}"; then rc=0; else rc=1; fi
result "a scanner killed for memory: exit 2, 'scan skipped: not enough memory', a notification" "${rc}"
: > "${LOG}"
shield scan-new >/dev/null
[[ ! -e "${HOME}/Downloads/big.iso" ]] && grep -q "clamscan .*${HOME}/Downloads/big.iso" "${LOG}"
result "after a scan skipped for memory, scan-new tries those files again" $?

# Killed after it reported a threat: still an error. What it never reached is not remembered.
D="${HOME}/Downloads"
rm -rf "${D}"; mkdir -p "${D}"; sleep 1; touch "${STATE}/realtime.stamp"; sleep 1
printf '%s' "${EICAR}" > "${D}/a-bad.exe"; echo clean > "${D}/b-unreached.exe"
touch "${WORK}/oom-late"; : > "${LOG}"
err="$(shield scan-new 2>&1 >/dev/null)"; rc=$?
if [[ "${rc}" -eq 2 && "${err}" == *"scan skipped: not enough memory"* ]] && grep -qx 'result=error' "${STATE}/last-realtime" \
    && grep -q '^notify-send .*Scan skipped: not enough memory' "${LOG}" \
    && ! grep -q 'b-unreached.exe' "${STATE}/realtime.seen"; then rc=0; else rc=1; fi
result "a scanner killed after a verdict: exit 2, 'scan skipped', nothing remembered as scanned" "${rc}"
printf '%s' "${EICAR}" > "${D}/c-bad.exe"
shield scan "${D}" >/dev/null 2>&1; rc=$?
rm -f "${WORK}/oom-late"
if [[ "${rc}" -eq 2 ]] && grep -qx 'result=error' "${STATE}/last-scan"; then rc=0; else rc=1; fi
result "the weekly scan killed after a verdict: exit 2, result=error" "${rc}"

# --- what real-time protection remembers as scanned ---------------------------------------------
# A file replaced by another of the same size and mtime (mv over it; unzip, curl -R, wget -N and
# cp -p keep the mtime) is a different file: scanned.
rm -rf "${D}"; mkdir -p "${D}"; sleep 1; touch "${STATE}/realtime.stamp"; sleep 1
SAME="$(printf '%*s' "${#EICAR}" '' | tr ' ' A)"  # as long as the EICAR string
printf '%s' "${SAME}" > "${D}/tool.exe"; touch -d '2020-01-01 00:00' "${D}/tool.exe"
shield scan-new >/dev/null
printf '%s' "${EICAR}" > "${WORK}/tool.exe"; touch -d '2020-01-01 00:00' "${WORK}/tool.exe"
mv -f "${WORK}/tool.exe" "${D}/tool.exe"
: > "${LOG}"
shield scan-new >/dev/null
if [[ ! -e "${D}/tool.exe" ]] && grep -q "^clamscan .*${D}/tool.exe" "${LOG}"; then rc=0; else rc=1; fi
result "scan-new scans a file replaced (mv) by one of the same size and mtime" "${rc}"

printf '%s' "${SAME}" > "${D}/notes.bin"; touch -d '2020-01-01 00:00' "${D}/notes.bin"
shield scan-new >/dev/null
printf '%s' "${EICAR}" > "${D}/notes.bin"; touch -d '2020-01-01 00:00' "${D}/notes.bin"
: > "${LOG}"
shield scan-new >/dev/null
if [[ ! -e "${D}/notes.bin" ]] && grep -q "^clamscan .*${D}/notes.bin" "${LOG}"; then rc=0; else rc=1; fi
result "scan-new scans a file rewritten in place with the same size and mtime" "${rc}"

# realtime.seen from 1.1.1 before this fix (size, mtime, path): such a line counts as not scanned.
echo clean > "${D}/old-format.txt"
shield scan-new >/dev/null
printf '%s\t%s\t%s\n' "$(stat -c %s "${D}/old-format.txt")" "$(stat -c %Y "${D}/old-format.txt")" \
    "${D}/old-format.txt" > "${STATE}/realtime.seen"
touch -d '-1 hour' "${STATE}/realtime.stamp"
: > "${LOG}"
shield scan-new >/dev/null; rc=$?
if [[ "${rc}" -eq 0 ]] && grep -q "^clamscan .*${D}/old-format.txt" "${LOG}" \
    && grep -qP "^\d+\t\d+\t\d+\.\d{9}\t\d+\t${D}/old-format.txt$" "${STATE}/realtime.seen"; then rc=0; else rc=1; fi
result "an older realtime.seen line counts as not scanned and is rewritten" "${rc}"

# A file dated in the future: scanned once, and scan-new still ends.
rm -rf "${D}"; mkdir -p "${D}"; sleep 1; touch "${STATE}/realtime.stamp"; sleep 1
echo hi > "${D}/future.txt"; touch -d '+1 day' "${D}/future.txt"
: > "${LOG}"
NOVRIN_SHIELD_QUIET_SECS=1 NOVRIN_SHIELD_MAX_WAIT_SECS=3 timeout 20 bash "${SCRIPT}" scan-new >/dev/null; rc=$?
first="$(grep -c "^clamscan .*future.txt" "${LOG}")"
: > "${LOG}"
NOVRIN_SHIELD_QUIET_SECS=1 NOVRIN_SHIELD_MAX_WAIT_SECS=3 timeout 20 bash "${SCRIPT}" scan-new >/dev/null
again="$(grep -c "^clamscan .*future.txt" "${LOG}")"
if [[ "${rc}" -eq 0 && "${first}" -eq 1 && "${again}" -eq 0 ]]; then rc=0; else rc=1; fi
result "a file dated in the future is scanned once and does not keep scan-new running" "${rc}"

# A file written in place for longer than the longest wait: the others are scanned at the limit,
# that one once, when it has settled.
rm -rf "${D}"; mkdir -p "${D}"; sleep 1; touch "${STATE}/realtime.stamp"; sleep 1
echo finished > "${D}/done.txt"
: > "${LOG}"
( for _ in $(seq 16); do echo chunk >> "${D}/stream.bin"; sleep 0.3; done
  printf '%s' "${EICAR}" >> "${D}/stream.bin" ) &
writer=$!
NOVRIN_SHIELD_QUIET_SECS=1 NOVRIN_SHIELD_MAX_WAIT_SECS=2 timeout 30 bash "${SCRIPT}" scan-new >/dev/null
wait "${writer}"
if [[ "$(grep -c "^clamscan .*stream.bin" "${LOG}")" -eq 1 && "$(grep -c "^clamscan .*done.txt" "${LOG}")" -eq 1 \
    && ! -e "${D}/stream.bin" ]]; then rc=0; else rc=1; fi
result "a file still being written at the longest wait is scanned once, when complete" "${rc}"

# Stopped while scanning: no temporary stamp is left behind.
rm -f "${STATE}"/realtime.stamp.*
echo slow > "${D}/slow.txt"
touch "${WORK}/slow"
bash "${SCRIPT}" scan-new >/dev/null 2>&1 &
pid=$!
sleep 1; kill -TERM "${pid}"; wait "${pid}"; stopped=$?
rm -f "${WORK}/slow"
if compgen -G "${STATE}/realtime.stamp.*" >/dev/null; then rc=1; else rc=0; fi
result "scan-new stopped while scanning leaves no temporary stamp" "${rc}"
if [[ "${stopped}" -eq 143 ]]; then rc=0; else rc=1; fi
result "scan-new stopped by SIGTERM exits 143 (got ${stopped})" "${rc}"

# A file replaced while the scanner runs, after the scanner read it: recorded as it was when listed,
# so the new file is scanned (in this run or the next), never taken as already scanned.
rm -rf "${D}"; mkdir -p "${D}"; sleep 1; touch "${STATE}/realtime.stamp"; sleep 1
echo clean > "${D}/swap.exe"
printf '%s' "${EICAR}" > "${WORK}/swap.exe"
rm -f "${WORK}/read-done"; touch "${WORK}/slow-late"
bash "${SCRIPT}" scan-new >/dev/null 2>&1 &
pid=$!
for _ in $(seq 100); do [[ -e "${WORK}/read-done" ]] && break; sleep 0.1; done
mv -f "${WORK}/swap.exe" "${D}/swap.exe"
rm -f "${WORK}/slow-late"
wait "${pid}"
shield scan-new >/dev/null 2>&1
if [[ -e "${WORK}/read-done" && ! -e "${D}/swap.exe" ]]; then rc=0; else rc=1; fi
result "a file replaced during the scan is scanned, not remembered as scanned" "${rc}"

# The scanner could not read one file (exit 2, "incomplete"): the rest of the batch is remembered
# and not scanned again; the unreadable one is tried again.
rm -rf "${D}"; mkdir -p "${D}"; sleep 1; touch "${STATE}/realtime.stamp"; sleep 1
echo fine > "${D}/readable.txt"; echo locked > "${D}/locked.bin"; chmod 000 "${D}/locked.bin"
shield scan-new >/dev/null 2>&1
first="$(sed -n 's/^result=//p' "${STATE}/last-realtime")"
touch -d '-1 hour' "${STATE}/realtime.stamp"  # both listed again as changed since the last run
: > "${LOG}"
shield scan-new >/dev/null 2>&1
if [[ "${first}" == incomplete ]] && grep -q "^clamscan .*${D}/locked.bin" "${LOG}" \
    && ! grep -q "readable.txt" "${LOG}" && ! grep -q "locked.bin" "${STATE}/realtime.seen"; then rc=0; else rc=1; fi
result "an incomplete scan remembers all but the unreadable file, which is tried again" "${rc}"
chmod 600 "${D}/locked.bin"

# NOVRIN_SHIELD_MAX_WAIT_SECS=0 while a file keeps being written: it looks about once a second,
# it does not spin (counted by the finds it runs).
rm -rf "${D}"; mkdir -p "${D}"; sleep 1; touch "${STATE}/realtime.stamp"; sleep 1
mkdir -p "${WORK}/spin-bin"
printf '#!/usr/bin/bash\necho >> "%s"\nexec %q "$@"\n' "${WORK}/finds" "$(command -v find)" > "${WORK}/spin-bin/find"
chmod +x "${WORK}/spin-bin/find"; : > "${WORK}/finds"
( for _ in $(seq 10); do echo chunk >> "${D}/grow.bin"; sleep 0.3; done ) &
writer=$!
PATH="${WORK}/spin-bin:${PATH}" NOVRIN_SHIELD_QUIET_SECS=1 NOVRIN_SHIELD_MAX_WAIT_SECS=0 \
    timeout 30 bash "${SCRIPT}" scan-new >/dev/null 2>&1; rc=$?
wait "${writer}"
finds="$(wc -l < "${WORK}/finds")"
if [[ "${rc}" -eq 0 && "${finds}" -lt 60 ]]; then rc=0; else rc=1; fi
result "with no wait allowed (MAX_WAIT_SECS=0) a busy Downloads is not polled in a spin (${finds} finds)" "${rc}"

# --- the scan units: memory limits and the real-time debounce ---------------------------------
UNITS="${HERE}/../linux/systemd"
missing=""
for u in novrin-shield-realtime.service novrin-shield-scan.service; do
    for want in MemoryHigh=1200M MemoryMax=1600M MemorySwapMax=0 OOMPolicy=continue OOMScoreAdjust=1000; do
        grep -qx "${want}" "${UNITS}/${u}" || missing+=" ${u}:${want}"
    done
done
if [[ -z "${missing}" ]]; then rc=0; else rc=1; fi
result "both scan services cap memory, without swap, and give way first (missing:${missing:- none})" "${rc}"
grep -qx 'Environment=NOVRIN_SHIELD_QUIET_SECS=10 NOVRIN_SHIELD_MAX_WAIT_SECS=300' "${UNITS}/novrin-shield-realtime.service" \
    && grep -qx 'Type=oneshot' "${UNITS}/novrin-shield-realtime.service"
result "the real-time service waits for 10 quiet seconds (at most 300) and runs one at a time" $?
grep -qx 'SuccessExitStatus=1 143' "${UNITS}/novrin-shield-realtime.service"
result "the real-time service is not failed by a threat found (1) or by being stopped (143)" $?

# --- a crafted file name cannot get another file quarantined ----------------------------------
# A folder named "x<line break>" holding <HOME>/Documents/thesis.pdf: the scanner's verdict on the
# infected file there prints as "...x" then "<HOME>/Documents/thesis.pdf: ... FOUND".
echo "my thesis" > "${HOME}/Documents/thesis.pdf"
DROP="${WORK}/drop"
mkdir -p "${DROP}/x"$'\n'"${HOME}/Documents"
printf '%s' "${EICAR}" > "${DROP}/x"$'\n'"${HOME}/Documents/thesis.pdf"
before="$(shield quarantine list | wc -l)"
shield scan "${DROP}" "${HOME}/Documents" >/dev/null
grep -qx "${HOME}/Documents/thesis.pdf: Eicar-Test-Signature FOUND" "${STATE}/last-scan.log"
result "the stand-in scanner prints the crafted two-line verdict" $?
if [[ "$(cat "${HOME}/Documents/thesis.pdf")" == "my thesis" && "$(shield quarantine list | wc -l)" -eq "${before}" ]]; then rc=0; else rc=1; fi
result "a crafted name's second line does not quarantine the file it names" "${rc}"
[[ -f "${DROP}/x"$'\n'"${HOME}/Documents/thesis.pdf" ]] && grep -q '^suspicious file name' "${STATE}/last-scan.log" \
    && grep -qx 'suspicious_names=1' "${STATE}/last-scan"
result "a name with a line break is reported as suspicious and not quarantined" $?
rm -rf "${DROP}"

printf '%s' "${EICAR}" > "${HOME}/Desktop/elsewhere.com"
echo "${HOME}/Desktop/elsewhere.com: Eicar-Test-Signature FOUND" > "${WORK}/extra-found"
before="$(shield quarantine list | wc -l)"
shield scan "${HOME}/Documents" >/dev/null
[[ -f "${HOME}/Desktop/elsewhere.com" && "$(shield quarantine list | wc -l)" -eq "${before}" ]] \
    && grep -qx 'not_acted_on=1' "${STATE}/last-scan"
result "a verdict on a file outside what was scanned is ignored" $?
rm -f "${WORK}/extra-found" "${HOME}/Desktop/elsewhere.com"

echo "${pass} passed, ${fail} failed"
[[ "${fail}" -eq 0 ]]

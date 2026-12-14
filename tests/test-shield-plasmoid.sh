#!/usr/bin/env bash
# Static checks for the Novrin Shield tray plasmoid (org.novrin.shield): its metadata, the only
# commands it runs, the score colours of the tray icon, the Delete and USB confirmations, polling
# only while open, theme colours and its desktop entry. qmllint when present.
# Usage: bash tests/test-shield-plasmoid.sh
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
RUNTIME="${HERE}/../linux"
PLASMOID="${RUNTIME}/plasmoid/org.novrin.shield"
UI="${PLASMOID}/contents/ui"
DESKTOP="${RUNTIME}/applications/org.novrin.shield.desktop"
pass=0; fail=0
result() {  # result DESCRIPTION STATUS
    if [[ "$2" -eq 0 ]]; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi
}

python3 - "${PLASMOID}/metadata.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1], encoding="utf-8"))
ok = (m["KPlugin"]["Id"] == "org.novrin.shield" and m.get("X-Plasma-NotificationArea") == "true"
      and m.get("KPackageStructure") == "Plasma/Applet" and m["KPlugin"]["Icon"] == "security-high-symbolic")
sys.exit(0 if ok else 1)
PY
result "metadata: id org.novrin.shield, a system tray entry with the shield icon" $?

# Commands: run() is called only by av(), net() and netRoot(), which prefix exactly
# novrin-shield, novrin-shield-net and pkexec /usr/libexec/novrin-shield-net, and by openWindow(),
# which runs exactly plasmawindowed org.novrin.shield (the popup's Open Shield); every call of the
# three wrappers is one of the allowed command lines (ID: the quarantine entry's id).
python3 - "${UI}" <<'PY'
import pathlib, re, sys
ALLOWED = {
    "av": {("av-status",), ("scan", "quick"), ("scan", "full"), ("quarantine", "list"),
           ("quarantine", "restore", "ID"), ("quarantine", "delete", "ID"), ("realtime", "on"), ("realtime", "off")},
    "net": {("score",), ("firewall", "status"), ("dns", "status"), ("usb", "status"), ("usb", "blocked")},
    "netRoot": {("firewall", "mode", "home"), ("firewall", "mode", "public"), ("firewall", "open-wifi", "on"),
                ("firewall", "open-wifi", "off"), ("dns", "strict"), ("dns", "opportunistic"), ("dns", "off"),
                ("usb", "on"), ("usb", "off"), ("usb", "allow", "ID")},
}
src = "\n".join(f.read_text(encoding="utf-8") for f in sorted(pathlib.Path(sys.argv[1]).glob("*.qml")))
bad = []
wrappers = {
    "av": 'function av(args, done) { run(["novrin-shield"].concat(args), done); }',
    "net": 'function net(args, done) { run(["novrin-shield-net"].concat(args), done); }',
    "netRoot": 'function netRoot(args, done) { run(["pkexec", "/usr/libexec/novrin-shield-net"].concat(args), done); }',
    "openWindow": 'function openWindow() { run(["plasmawindowed", "org.novrin.shield"], () => {}); }',
}
for name, line in wrappers.items():
    if line not in src: bad.append(f"wrapper {name} changed")
if len(re.findall(r"(?<!function )\brun\(", src)) != 4: bad.append("run( used outside the three wrappers and openWindow")
if len(re.findall(r"\bconnectSource\(", src)) != 1: bad.append("connectSource used outside run()")
calls = 0
for m in re.finditer(r"\b(av|net|netRoot)\(\[([^\]]*)\]", src):
    calls += 1
    args = tuple("ID" if a.strip() == "id" else a.strip().strip('"') for a in m.group(2).split(","))
    if args not in ALLOWED[m.group(1)]: bad.append(f"{m.group(1)}{args}")
if re.search(r"\b(av|net|netRoot)\((?!\[|args)", src): bad.append("a wrapper called without a literal list")
for b in bad: print("   ", b)
sys.exit(0 if calls >= 20 and not bad else 1)
PY
result "commands: only novrin-shield, novrin-shield-net, pkexec novrin-shield-net (allowed arguments) and plasmawindowed org.novrin.shield" $?

# Score colours, evaluated: green from 80, amber 50-79, red below 50, text colour while unknown.
node - "${UI}/main.qml" <<'JS'
const src = require("fs").readFileSync(process.argv[2], "utf8");
const body = src.match(/function scoreColor\(value\) \{[\s\S]*?\n    \}/)[0];
const Kirigami = { Theme: { textColor: "text", positiveTextColor: "green", neutralTextColor: "amber", negativeTextColor: "red" } };
const scoreColor = new Function("Kirigami", body + "; return scoreColor;")(Kirigami);
const want = [[-1, "text"], [0, "red"], [49, "red"], [50, "amber"], [79, "amber"], [80, "green"], [100, "green"]];
const bad = want.filter(([v, c]) => scoreColor(v) !== c);
bad.forEach(([v, c]) => console.log(`    ${v}: ${scoreColor(v)}, want ${c}`));
process.exit(bad.length ? 1 : 0);
JS
result "score colours: green from 80, amber 50 to 79, red below 50" $?
grep -q 'isMask: true' "${UI}/main.qml" && grep -q 'color: root.scoreColor(root.score)' "${UI}/main.qml" \
    && python3 -c 'import sys,re; s=open(sys.argv[1]).read(); p=s[s.index("Tray popup: compact"):s.index("Window: the app")]; sys.exit(0 if re.search(r"Kit\.ScoreRing \{[^}]*score: view\.store\.score", p) else 1)' "${UI}/FullView.qml"
result "the tray icon takes the score's colour; the tray popup shows the score on the kit's ring" $?

# Deleting a quarantined file and turning USB protection on start only from their dialogs.
python3 - "${UI}" <<'PY'
import pathlib, re, sys
def block_after(src, start):
    i = src.index("{", start); depth = 0
    for j in range(i, len(src)):
        depth += {"{": 1, "}": -1}.get(src[j], 0)
        if depth == 0: return i, j
def accepted(src, dialog):
    m = re.search(r"\bid:\s*%s\b" % dialog, src)
    if not m: return None
    head = src.rfind("Kirigami.PromptDialog {", 0, m.start())
    d0, d1 = block_after(src, head)
    acc = src.find("onAccepted:", d0, d1)
    return src[acc:src.find("\n    }", acc)] if acc >= 0 else None
main = (pathlib.Path(sys.argv[1]) / "main.qml").read_text(encoding="utf-8")
full = (pathlib.Path(sys.argv[1]) / "FullView.qml").read_text(encoding="utf-8")
ok = True
dele, usb = accepted(full, "confirmDelete"), accepted(full, "confirmUsb")
ok &= bool(dele) and "deleteForGood(" in dele and full.count("deleteForGood(") == 1
ok &= "deleteForGood(" not in main.replace("function deleteForGood(", "")
ok &= main.count('"quarantine", "delete"') == 1 and re.search(r'function deleteForGood\(id\) \{[^}]*"quarantine", "delete"', main) is not None
ok &= bool(usb) and "setUsb(true)" in usb and full.count("setUsb(true)") == 1 and "setUsb(true)" not in main
ok &= "Keyboards and mice are always allowed. Other USB devices are allowed only if they are plugged in now, so plug them in first." in full
ok &= "This cannot be undone." in full and 'text: i18n("Delete")' in full
sys.exit(0 if ok else 1)
PY
result "confirmations: Delete and USB-on run only from their dialogs, with the agreed USB warning" $?

# Polling: one 60 s timer that runs only while the view is open; a refresh when it opens.
python3 - "${UI}/main.qml" <<'PY'
import re, sys
src = open(sys.argv[1], encoding="utf-8").read()
timers = re.findall(r"Timer \{(.*?)\n    \}", src, re.S)
ok = (len(timers) == 1 and "60 * 1000" in timers[0] and "running: root.viewOpen" in timers[0]
      and "readonly property bool viewOpen: expanded || windowed" in src
      and "onExpandedChanged: if (root.expanded) refreshAll()" in src)
sys.exit(0 if ok else 1)
PY
result "polling: every 60 s while open, nothing while closed" $?

# Blocked USB devices: listed with the rest of the view while protection is on, each with Allow.
python3 - "${UI}" <<'PY'
import pathlib, re, sys
main = (pathlib.Path(sys.argv[1]) / "main.qml").read_text(encoding="utf-8")
full = (pathlib.Path(sys.argv[1]) / "FullView.qml").read_text(encoding="utf-8")
refresh = re.search(r"function refreshAll\(\) \{(.*?)\n    \}", main, re.S).group(1)
ok = 'net(["usb", "blocked"]' in refresh
ok &= re.search(r'function allowUsb\(id\) \{[^}]*netRoot\(\["usb", "allow", id\]', main) is not None
ok &= main.count('"usb", "allow"') == 1 and full.count("allowUsb(") == 1 and "allowUsb(modelData.id)" in full
ok &= 'i18n("Blocked devices")' in full and 'i18n("No blocked devices")' in full and 'text: i18n("Allow")' in full
usb = full[full.index('i18n("USB devices")'):]
ok &= usb.count('view.store.usb.protection === "on"') >= 4 and "modelData.product" in usb
sys.exit(0 if ok else 1)
PY
result "USB: blocked devices (name, vendor:product, Allow) shown while protection is on, refreshed with the view" $?

grep -q 'text: i18n("Blocks unknown USB devices")' "${UI}/FullView.qml" && ! grep -n 'i18n("[^"]*USBGuard' "${UI}"/*.qml
result "wording: plain labels (no USBGuard in what the person reads)" $?
grep -qF "Some VPNs' own DNS may stop resolving names." "${UI}/FullView.qml"
result "wording: strict DNS warns that some VPNs' own DNS may stop resolving" $?
# The Novrin look's fixed palette lives in one place, the kit's design tokens (kit/Tokens.qml).
kit_qml=()
for f in "${UI}"/kit/*.qml; do [[ "${f}" == */Tokens.qml ]] || kit_qml+=("${f}"); done
! grep -nE '#[0-9a-fA-F]{3,8}\b|Qt\.(rgba?|hsla?|hsva?)\(|color:\s*"' "${UI}"/*.qml "${kit_qml[@]}"
result "colours: no hard-coded colour literals (the view and its kit) outside the kit's Tokens.qml" $?

# Banned words (case-insensitive, whole words) in what the person reads and in comments: the
# widget's QML string literals and comments. Code is not checked, so property access on parsed CLI
# data (entry.threat, usb.protection) stays allowed. The one exemption is the proper name Secure
# Boot, which the score's secure_boot check reports.
# STEP2_PENDING: files left out while the new look's rewrite was under way; none now.
STEP2_PENDING=()
python3 - "${UI}" "${STEP2_PENDING[@]}" <<'PY2'
import pathlib, re, sys
ui = pathlib.Path(sys.argv[1]); pending = set(sys.argv[2:])
BANNED = re.compile(r"\b(virus|malware|threats?|protected|protection|safe|secure|anonymous)\b", re.I)
def texts(line):
    """The string literals and the comment of one line of QML/JS (regex literals skipped)."""
    out, i, n, prev = [], 0, len(line), ""
    while i < n:
        c = line[i]
        if c in "\"'`":
            j, buf = i + 1, []
            while j < n and line[j] != c:
                if line[j] == "\\": j += 1
                if j < n: buf.append(line[j])
                j += 1
            out.append("".join(buf)); i = j + 1; prev = c; continue
        if line.startswith("//", i) or line.startswith("/*", i) or line.startswith("*", i) and not line[:i].strip():
            out.append(line[i:]); break
        if c == "/" and prev in "(,=:[!&|?{};+":  # a regex literal: skip to its closing slash
            j = i + 1
            while j < n and line[j] != "/":
                j += 2 if line[j] == "\\" else 1
            i = j + 1; prev = "/"; continue
        if not c.isspace(): prev = c
        i += 1
    return out
bad = []
for f in sorted(ui.rglob("*.qml")):
    rel = str(f.relative_to(ui))
    if rel in pending: print(f"    skip {rel} (pending the step-2 rewrite)"); continue
    for n, line in enumerate(f.read_text(encoding="utf-8").splitlines(), 1):
        for t in texts(line):
            for m in BANNED.finditer(t.replace("Secure Boot", "")):
                bad.append(f"{rel}:{n}: {m.group(0)}")
for b in bad: print("   ", b)
sys.exit(1 if bad else 0)
PY2
result "wording: no banned words (virus, malware, threat(s), protected, protection, safe, secure, anonymous) in the QML's text and comments" $?

# The check-up, evaluated: FullView.qml's own functions and bindings run in node against a stand-in
# view (its bare names resolved through `with`), the timers replaced by calls of their handlers.
read -r -d '' FULLVIEW_JS <<'JS'
const src = require("fs").readFileSync(process.argv[2], "utf8");
function fnText(name) {
    const i = src.indexOf("    function " + name + "(");
    if (i < 0) throw new Error("no function " + name);
    let d = 0, k = src.indexOf("{", i);
    for (; k < src.length; k++) { d += src[k] === "{" ? 1 : src[k] === "}" ? -1 : 0; if (d === 0) break; }
    return src.slice(i, k + 1).trim().replace(/^function \w+/, "function");
}
function propExpr(name) {
    const m = src.match(new RegExp("readonly property \\w+ " + name + ": (.*)"));
    if (!m) throw new Error("no property " + name);
    return m[1];
}
const i18n = (t, ...a) => a.reduce((s, v, n) => s.replace("%" + (n + 1), v), t);
const i18np = (one, many, n) => i18n(n === 1 ? one : many, n);
function makeView(fns, props) {
    const timer = () => ({ running: false, restart() { this.running = true; }, stop() { this.running = false; } });
    const v = { i18n, i18np, refreshes: 0, answered: {}, late: {}, checking: false, ran: false, step: 0, dwelt: false,
                detail: -1, attentionCount: 0, dwell: timer(), deadline: timer(),
                checks: [["firewall"], ["usb", "usbBlocked"], ["dns"], ["score"], ["score"], ["score"]].map(s => ({ sources: s })) };
    v.store = { score: 58, refreshAll() { v.refreshes += 1; } };
    const scoped = body => new Function("v", "with (v) { " + body + " }");
    props.forEach(p => Object.defineProperty(v, p, { get: () => scoped("return (" + propExpr(p) + ");")(v) }));
    Object.assign(v, scoped("return {" + fns.map(f => f + ": " + fnText(f)).join(",\n") + "};")(v));
    return v;
}
const bad = [];
const want = (what, got, exp) => { if (JSON.stringify(got) !== JSON.stringify(exp)) bad.push(`${what}: ${JSON.stringify(got)}, want ${JSON.stringify(exp)}`); };
const finish = () => { bad.forEach(b => console.log("    " + b)); process.exit(bad.length ? 1 : 0); };
JS
fullview_js() { node - "${UI}/FullView.qml" < <(printf '%s\n' "${FULLVIEW_JS}"; cat); }

# A score known from before is not a check-up: the window opens idle (the hero shows the last
# score) and shows the summary only after a check-up has run since it opened.
fullview_js <<'JS' && grep -qF 'i18n("Last score: %1 of 100", view.store.score)' "${UI}/FullView.qml"
try {
    const v = makeView([], ["phase"]);
    want("score known, no check-up", v.phase, "idle");
    v.checking = true; want("checking", v.phase, "running");
    v.checking = false; v.ran = true; want("after a check-up", v.phase, "done");
} catch (e) { bad.push(e.message); }
finish();
JS
result "check-up: opening with a known score shows idle with the last score, done only after a check-up ran" $?

# The step machine: a step moves on when its answers are in and it has been shown its moment;
# Stop ends it; the last step finishes it; a step whose answers do not come within the deadline
# could not be checked and the next starts, so a check-up always ends.
fullview_js <<'JS' && tr '\n' ' ' < "${UI}/FullView.qml" | grep -qE 'interval: 15 \* 1000 +onTriggered: view\.stepTimedOut\(\)'
try {
    const fns = ["checkUp", "stopCheckUp", "beginStep", "stepAnswered", "nextStep", "advance", "dwellDone", "stepTimedOut", "markAnswered"];
    let v = makeView(fns, ["phase", "sources", "answeredAll"]);
    v.checkUp();
    want("start", [v.checking, v.step, v.refreshes, v.dwell.running, v.deadline.running], [true, 0, 1, true, true]);
    v.dwellDone(); want("shown, not answered", v.step, 0);
    v.markAnswered("firewall"); want("answered and shown", v.step, 1);
    v.markAnswered("usb"); v.markAnswered("usbBlocked"); want("answered, not yet shown", v.step, 1);
    v.dwellDone(); want("step 2", v.step, 2);
    v.markAnswered("dns"); v.dwellDone(); v.markAnswered("score");
    v.dwellDone(); v.dwellDone(); want("last step", [v.step, v.checking], [5, true]);
    v.dwellDone(); want("finished", [v.checking, v.ran, v.phase, v.answeredAll, v.deadline.running], [false, true, "done", true, false]);

    v = makeView(fns, ["phase"]);
    v.checkUp(); v.stopCheckUp();
    want("stopped", [v.checking, v.ran, v.phase, v.dwell.running, v.deadline.running], [false, false, "idle", false, false]);
    v.markAnswered("firewall"); v.dwellDone(); want("nothing moves after Stop", [v.checking, v.step], [false, 0]);

    v = makeView(fns, ["phase", "sources", "answeredAll"]);
    v.checkUp(); v.markAnswered("firewall"); v.dwellDone(); v.markAnswered("usb");
    v.stepTimedOut();
    want("timed out: next step", [v.step, v.checking], [2, true]);
    want("timed out: the unanswered source", v.late, { usbBlocked: true });
    for (let i = 0; i < 6; i++) v.stepTimedOut();
    want("timed out every step: finished", [v.checking, v.ran, v.phase, v.answeredAll], [false, true, "done", true]);
} catch (e) { bad.push(e.message); }
finish();
JS
result "check-up steps: advance, Stop, finish, and a 15 s deadline per step that moves on (Check never stays disabled)" $?

# The tray popup: Checking until every source has answered, then what needs attention and, in
# grey, what could not be checked, as on Home.
fullview_js <<'JS' && python3 - "${UI}/FullView.qml" <<'PY'
try {
    const v = makeView(["markAnswered", "advance", "stepAnswered", "popupLine"], ["sources", "answeredAll"]);
    want("nothing answered", v.popupLine(), "Checking…");
    ["firewall", "usb", "usbBlocked", "dns"].forEach(s => v.markAnswered(s));
    want("the score not answered", v.popupLine(), "Checking…");
    v.markAnswered("score");
    want("all answered", v.popupLine(), "Nothing needs attention");
    v.attentionCount = 2; want("two need attention", v.popupLine(), "2 need attention");
    v.checking = true; want("while checking", v.popupLine(), "Checking…");
} catch (e) { bad.push(e.message); }
finish();
JS
import sys
s = open(sys.argv[1], encoding="utf-8").read()
p = s[s.index("Tray popup: compact"):s.index("Window: the app")]
sys.exit(0 if "view.popupLine()" in p and 'i18np("%1 couldn\'t be checked"' in p and "view.unknownCount > 0" in p else 1)
PY
result "tray popup: Checking until every source answered, then what needs attention and what couldn't be checked" $?

# A sheet (details or Settings) takes the keyboard: Home and the rail leave the Tab order while
# one is open, and closing it gives the focus back to the control that opened it.
python3 - "${UI}/FullView.qml" <<'PY'
import re, sys
s = open(sys.argv[1], encoding="utf-8").read()
ok = "readonly property bool sheetOpen: detail >= 0 || page !== 0" in s
ok &= "enabled: !view.sheetOpen" in s and "activeFocusOnTab: !view.sheetOpen" in s
ok &= "onClicked: view.openDetail(index, tile)" in s and "view.openSettings(settingsButton)" in s
ok &= re.search(r"onDetailChanged: if \(detail < 0 && detailOpener\).*detailOpener\.forceActiveFocus\(\)", s) is not None
ok &= re.search(r"onPageChanged: if \(page === 0 && settingsOpener\).*settingsOpener\.forceActiveFocus\(\)", s) is not None
home = s[s.index("            id: home\n"):s.index("        // The details of one check")]
ok &= "id: detailSheet" not in home  # the sheet is not inside Home, which is disabled under it
sys.exit(0 if ok else 1)
PY
result "sheets: Home and the rail out of the Tab order while a sheet is open; the focus returns to its opener" $?

# The window reads everything again each time it is shown again, as the VPN widget does.
grep -qF 'onLiveChanged: if (view.live && view.store.windowed) view.store.refreshAll()' "${UI}/FullView.qml"
result "window: everything is read again when the window is shown again" $?

# The app kit (contents/ui/kit): its parts are there and FullView uses it.
KIT_FILES=(Fill GlassTile HeroCard NovrinBackdrop NovrinSwitch RoundAction ScoreRing StatusDot Tokens)
ok=0
for f in "${KIT_FILES[@]}"; do test -s "${UI}/kit/${f}.qml" || { echo "    missing kit/${f}.qml"; ok=1; }; done
grep -qx 'import "kit" as Kit' "${UI}/FullView.qml" || ok=1
result "kit: the shared components are in contents/ui/kit and FullView imports them" "${ok}"

# The window is an app, the tray popup compact; Open Shield only in the compact view.
grep -qF 'Layout.preferredWidth: root.windowed ? Kirigami.Units.gridUnit * 54 : Kirigami.Units.gridUnit * 22' "${UI}/main.qml" \
    && grep -qF 'readonly property bool appMode: store.windowed && width >= 720' "${UI}/FullView.qml" \
    && grep -q 'view.store.openWindow()' "${UI}/FullView.qml"
result "window: an app at 54 grid units wide, a compact popup in the tray with Open Shield" $?

# R22: the tray icon is the theme's own security-high glyph, a mask the score tints.
ok=0
grep -q 'source: "security-high-symbolic"' "${UI}/main.qml" || ok=1
grep -q 'Plasmoid.icon: "security-high-symbolic"' "${UI}/main.qml" || ok=1
result "R22: the tray icon is the theme's symbolic security-high glyph, distinct from VPN and Storage" "${ok}"

# The Start entry and the dock use the app's own icon, shipped in hicolor (scalable and 256 px).
ok=0
grep -qx 'Icon=org.novrin.shield' "${DESKTOP}" || ok=1
python3 - "${RUNTIME}/icons/hicolor/scalable/apps/org.novrin.shield.svg" <<'PY' || ok=1
import sys, xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
sys.exit(0 if root.tag.endswith("svg") and root.get("viewBox") == "0 0 512 512" else 1)
PY
head -c 8 "${RUNTIME}/icons/hicolor/256x256/apps/org.novrin.shield.png" | od -An -tx1 | grep -q '89 50 4e 47 0d 0a 1a 0a' || ok=1
python3 -c 'import struct,sys; d=open(sys.argv[1],"rb").read(24); sys.exit(0 if struct.unpack(">II", d[16:24]) == (256, 256) else 1)' \
    "${RUNTIME}/icons/hicolor/256x256/apps/org.novrin.shield.png" || ok=1
result "app icon: the desktop entry uses org.novrin.shield, shipped as a valid SVG and a 256x256 PNG" "${ok}"

grep -qx 'Exec=plasmawindowed org.novrin.shield' "${DESKTOP}" && grep -qx 'Categories=System;' "${DESKTOP}"
result "desktop entry: opens plasmawindowed org.novrin.shield" $?

if command -v qmllint >/dev/null 2>&1; then
    qmllint "${UI}"/*.qml "${UI}"/kit/*.qml >/dev/null 2>&1
    result "qmllint" $?
else
    echo "skip qmllint (not installed)"
fi

# R16-1: plasmawindowed puts the applet in an Application-form-factor containment (formfactor=4 in
# ~/.config/plasmawindowed-appletsrc), so a window must count as windowed there, not only on Planar.
grep -qF 'readonly property bool windowed: Plasmoid.formFactor === PlasmaCore.Types.Planar || Plasmoid.formFactor === PlasmaCore.Types.Application' \
    "${UI}/main.qml"
result "a plasmawindowed window (Application form factor) opens the full app, not the popup (R16-1)" $?

# R19: the tray icon's right-click menu (Plasmoid.contextualActions, which the tray's menu lists)
# and a double click on the tray icon opening the app window (the first click's popup closed again).
# The actions run commands only through main.qml's functions, which the commands check above holds.
python3 - "${UI}/main.qml" <<'PY'
import re, sys
src = open(sys.argv[1], encoding="utf-8").read()
WANT = [(("Open Shield",), "root.openWindow()"), (("Quick scan",), 'root.scan("quick")'),
        (("Firewall: On", "Firewall: Off"), None)]
bad = []
m = re.search(r"\n    Plasmoid\.contextualActions: \[\n(.*?)\n    \]\n", src, re.S)
actions = re.findall(r"PlasmaCore\.Action \{(.*?)\n        \}", m.group(1), re.S) if m else []
if len(actions) != len(WANT): bad.append(f"{len(actions)} actions, want {len(WANT)}")
for body, (texts, trigger) in zip(actions, WANT):
    for t in texts:
        if f'i18n("{t}")' not in body: bad.append(f"no text {t!r}")
    got = re.search(r"onTriggered: (.*)", body)
    if (got.group(1).strip() if got else None) != trigger: bad.append(f"{texts[0]}: onTriggered {got and got.group(1)!r}, want {trigger!r}")
    if re.search(r"\b(run|av|net|netRoot)\(", body): bad.append(f"{texts[0]}: runs a command itself")
# The firewall item only reports the state (no on/off command in the contract): it cannot be chosen,
# and the state is read (novrin-shield-net firewall status) as the menu opens.
if len(actions) == 3 and "enabled: false" not in actions[2]: bad.append("the firewall item can be chosen")
if not re.search(r'function onContextualActionsAboutToShow\(\) \{\s*root\.net\(\["firewall", "status"\]', src):
    bad.append("the firewall state is not read as the menu opens")
c = re.search(r"compactRepresentation: MouseArea \{(.*?)\n    \}\n", src, re.S)
c = c.group(1) if c else ""
if "onClicked: root.expanded = !root.expanded" not in c: bad.append("a single click no longer toggles the popup")
if not re.search(r"onDoubleClicked: \{\s*root\.expanded = false;\s*root\.openWindow\(\);\s*\}", c):
    bad.append("onDoubleClicked does not close the popup and call openWindow()")
for b in bad: print("   ", b)
sys.exit(0 if not bad else 1)
PY
result "tray menu: Open Shield, Quick scan, Firewall: On/Off (reported); a double click opens the window (R19)" $?

# R21: the OS's KWin rule gives the plasmawindowed window this app's entry by matching its title
# exactly, so the window title stays the plasmoid's name.
! grep -qE 'Plasmoid\.title|^\s*title:' "${UI}/main.qml"
result "R21: main.qml leaves the window title at the plasmoid's name, which the KWin rule matches" $?

# R22: an injected-parameter-style bare `expanded` in a handler logs "Parameter "expanded" is not declared".
! grep -qE 'on[A-Za-z]+Changed: *(\{ *)?if \(expanded\)' "${PLASMOID}/contents/ui/main.qml"
result "R22: onExpandedChanged reads root.expanded, not a bare expanded" $?

echo "${pass} passed, ${fail} failed"
[[ ${fail} -eq 0 ]]

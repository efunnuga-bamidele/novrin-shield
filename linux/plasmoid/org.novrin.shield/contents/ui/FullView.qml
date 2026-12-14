// The Novrin Shield view. In its own window (plasmawindowed) it is an app drawn with the Novrin kit
// in ./kit (one Tokens instance, passed to each component): a slim rail (Home, Settings, Refresh)
// and the check-up on Home. Idle: the hero card and the round Check button. Running: the six
// checks in a 3 by 3 grid, the one being checked as a large tile that moves round the grid, each
// step done when its answers are in. Done: the score, the six results, and a sheet with the
// details of the one clicked. Settings is a sheet over Home with a tab each for file scans, the
// firewall, encrypted DNS and USB devices. In the tray popup it is compact: the score ring, the
// grade and what needs attention, Check and Open Novrin Shield.
// Deleting a quarantined file and blocking unknown USB devices each start only from their
// confirmation dialogs at the end of this file. Original Novrin work.
import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import org.kde.kirigami as Kirigami
import "kit" as Kit

Item {
    id: view
    property var store

    readonly property Kit.Tokens tokens: Kit.Tokens {}
    readonly property bool appMode: store.windowed && width >= 720
    readonly property bool busy: store.acting !== "" || store.scanning !== ""
    // 0 Home; 1 to 4 the tabs of the Settings sheet (File scans, Firewall, Encrypted DNS, USB devices).
    property int page: 0
    readonly property var pages: [
        { title: i18n("File scans"), icon: "system-search" },
        { title: i18n("Firewall"), icon: "network-connect" },
        { title: i18n("Encrypted DNS"), icon: "globe" },
        { title: i18n("USB devices"), icon: "drive-removable-media-usb" }
    ]
    // Shown: visible, in a window that is shown and not minimised. The kit's endless animations
    // run only then.
    readonly property bool live: view.visible && Window.window !== null && Window.window.visible && Window.window.visibility !== Window.Minimized

    // --- The check-up ------------------------------------------------------------------------
    // Six checks, each read from the answers it names (main.qml's refreshAll reads them all).
    readonly property var checks: [
        { name: i18n("Firewall"), emblem: "emblem-firewall", sources: ["firewall"],
          items: [i18n("Firewall running"), i18n("Network mode")] },
        { name: i18n("USB devices"), emblem: "emblem-usb", sources: ["usb", "usbBlocked"],
          items: [i18n("Unknown devices"), i18n("Blocked devices")] },
        { name: i18n("DNS"), emblem: "emblem-dns", sources: ["dns"],
          items: [i18n("Resolver"), i18n("Encrypted DNS")] },
        { name: i18n("Updates"), emblem: "emblem-updates", sources: ["score"],
          items: [i18n("Automatic updates")] },
        { name: i18n("Hardening"), emblem: "emblem-hardening", sources: ["score"],
          items: [i18n("System hardening"), i18n("App confinement (SELinux)")] },
        { name: i18n("Secure Boot"), emblem: "emblem-boot", sources: ["score"],
          items: [i18n("Secure Boot")] }
    ]
    readonly property var sources: ["firewall", "usb", "usbBlocked", "dns", "score"]
    property bool checking: false      // a check-up is running
    property bool ran: false           // a check-up finished since the view opened
    property int step: 0               // the check being looked at, while checking
    property var answered: ({})        // the answers in since the view opened, or since the check-up started
    property var late: ({})            // sources whose step ran out of time in this check-up
    property bool dwelt: false         // the current step has been shown for its moment
    property int detail: -1            // the check whose details sheet is open; -1 none
    // The control that opened the details sheet or Settings; the focus goes back to it on closing.
    property Item detailOpener: null
    property Item settingsOpener: null
    readonly property bool sheetOpen: detail >= 0 || page !== 0
    // Done only once a check-up has run since the view opened; a score known from before shows
    // on the idle hero as the last score.
    readonly property string phase: checking ? "running" : ran ? "done" : "idle"
    // Every source has answered (or its step ran out of time): until then the popup says Checking.
    readonly property bool answeredAll: sources.every(source => answered[source] === true || late[source] === true)
    // A step that ran out of time could not be checked, until its answers come in after all.
    readonly property var results: [0, 1, 2, 3, 4, 5].map(i => checks[i].sources.some(source => late[source] === true && answered[source] !== true)
        ? result("unknown", i18n("Couldn't be checked"), i18n("No answer came in time.")) : checkResult(i))
    readonly property int attentionCount: results.filter(r => r.kind === "attn").length
    readonly property int unknownCount: results.filter(r => r.kind === "unknown").length

    function checkUp() {
        answered = {};
        late = {};
        detail = -1;
        checking = true;
        beginStep(0);
        store.refreshAll();
    }
    function stopCheckUp() {
        dwell.stop();
        deadline.stop();
        checking = false;
    }
    function beginStep(i) {
        step = i;
        dwelt = false;
        dwell.restart();
        deadline.restart();
    }
    function stepAnswered(i) { return checks[i].sources.every(source => answered[source] === true); }
    function nextStep() {
        if (step === checks.length - 1) {
            dwell.stop();
            deadline.stop();
            checking = false;
            ran = true;
        } else {
            beginStep(step + 1);
        }
    }
    // The next step once this one's answers are in and it has been shown for its moment.
    function advance() {
        if (!checking || !dwelt || !stepAnswered(step)) return;
        nextStep();
    }
    function dwellDone() {
        dwelt = true;
        advance();
    }
    // The step's answers did not all come in time: it could not be checked; go on to the next.
    function stepTimedOut() {
        if (!checking) return;
        const l = Object.assign({}, late);
        checks[step].sources.forEach(source => { if (answered[source] !== true) l[source] = true; });
        late = l;
        nextStep();
    }
    function markAnswered(source) {
        const a = Object.assign({}, answered);
        a[source] = true;
        answered = a;
        advance();
    }
    Timer {
        id: dwell
        interval: view.tokens.reducedMotion ? 0 : 600
        onTriggered: view.dwellDone()
    }
    Timer {
        id: deadline
        interval: 15 * 1000
        onTriggered: view.stepTimedOut()
    }
    // The popup's line under the grade: what needs attention, once every source has answered.
    function popupLine() {
        if (checking || !answeredAll) return i18n("Checking…");
        return attentionCount > 0 ? i18np("%1 needs attention", "%1 need attention", attentionCount)
            : i18n("Nothing needs attention");
    }
    // Opening and closing the details sheet and Settings; closing gives the focus back to the opener.
    function openDetail(i, opener) {
        detailOpener = opener;
        detail = i;
    }
    function openSettings(opener) {
        settingsOpener = opener;
        page = 1;
    }
    onDetailChanged: if (detail < 0 && detailOpener) Qt.callLater(() => { if (view.detailOpener) view.detailOpener.forceActiveFocus(); })
    onPageChanged: if (page === 0 && settingsOpener) Qt.callLater(() => { if (view.settingsOpener) view.settingsOpener.forceActiveFocus(); })
    // Each answer of main.qml's refreshAll lands in one of these; a new answer is a new value.
    Connections {
        target: view.store
        function onFirewallChanged() { view.markAnswered("firewall"); }
        function onUsbChanged() { view.markAnswered("usb"); }
        function onUsbBlockedChanged() { view.markAnswered("usbBlocked"); }
        function onDnsChanged() { view.markAnswered("dns"); }
        function onScoreChecksChanged() { view.markAnswered("score"); }
    }
    // Escape closes the details sheet, or leaves Settings; not while a dialog is open.
    Shortcut {
        sequence: "Escape"
        enabled: view.appMode && (view.detail >= 0 || view.page !== 0) && !confirmDelete.visible && !confirmUsb.visible
        onActivated: {
            if (view.detail >= 0) view.detail = -1;
            else view.page = 0;
        }
    }

    function img(name) { return Qt.resolvedUrl("../images/" + name + ".svg"); }
    // One check's result: kind (ok, attn, unknown), its line, what was found and the fix offered.
    function result(kind, line, found, fixName, label) {
        return { kind: kind, line: line, found: found, fix: fixName || "", label: label || "" };
    }
    function checkResult(i) {
        const unknown = found => result("unknown", i18n("Couldn't be checked"), found);
        const c = store.scoreChecks;
        if (i === 0) {
            const f = store.firewall;
            if (!known(f)) return unknown(i18n("The firewall's status could not be read."));
            if (f.running === "no") return result("attn", i18n("Off"), i18n("The firewall is not running."));
            if (f.mode === "home") return result("ok", i18n("On · Home"), i18n("The firewall is on, in Home mode."));
            if (f.mode === "public") return result("ok", i18n("On · Public"), i18n("The firewall is on, in Public mode."));
            return result("attn", i18n("On · Custom"), i18n("The firewall is on, but not set to Home or Public."), "firewall-home", i18n("Use Home"));
        }
        if (i === 1) {
            const u = store.usb;
            if (!known(u)) return unknown(i18n("The USB device setting could not be read."));
            if (u.protection !== "on")
                return result("attn", i18n("Unknown devices allowed"), i18n("Any USB device plugged in works straight away."), "usb-on", i18n("Turn on"));
            const n = store.usbBlocked.length;
            return result("ok", n > 0 ? i18np("%1 device blocked", "%1 devices blocked", n) : i18n("Unknown devices blocked"),
                          i18n("USB devices you have not allowed are blocked."));
        }
        if (i === 2) {
            const d = store.dns;
            if (!known(d)) return unknown(i18n("The DNS setting could not be read."));
            if (d.mode === "strict") return result("ok", i18n("Encrypted · Strict"), i18n("Website lookups are always encrypted."));
            if (d.mode === "opportunistic") return result("ok", i18n("Encrypted"), i18n("Website lookups are encrypted whenever the network allows it."));
            return result("attn", i18n("Not encrypted"), i18n("Website lookups go out unencrypted."), "dns-on", i18n("Turn on"));
        }
        if (i === 3) {
            if (c.auto_updates === "yes") return result("ok", i18n("Automatic"), i18n("Updates are installed automatically."));
            if (c.auto_updates === "no") return result("attn", i18n("Automatic updates off"), i18n("Updates are not installed automatically."));
            return unknown(i18n("Whether updates are automatic could not be read."));
        }
        if (i === 4) {
            const off = [];
            if (c.hardening === "no") off.push(i18n("Extra system hardening is not active."));
            if (c.selinux_enforcing === "no") off.push(i18n("App confinement (SELinux) is not enforcing."));
            if (off.length === 2) return result("attn", i18n("Hardening and confinement off"), off.join(" "));
            if (off.length === 1) return result("attn", c.hardening === "no" ? i18n("Hardening not active") : i18n("Confinement not enforcing"), off[0]);
            if (c.hardening === "yes" && c.selinux_enforcing === "yes")
                return result("ok", i18n("Active"), i18n("Extra hardening is active and SELinux is enforcing."));
            return unknown(i18n("Hardening and confinement could not be read."));
        }
        if (c.secure_boot === "yes") return result("ok", i18n("On"), i18n("Secure Boot is on."));
        if (c.secure_boot === "no") return result("attn", i18n("Off"), i18n("Secure Boot is off in this computer's firmware settings."));
        return unknown(i18n("Secure Boot could not be checked on this computer."));
    }
    readonly property var why: [
        i18n("The firewall decides which devices on your network can reach this computer. Home lets devices you trust find it; Public hides it."),
        i18n("A USB stick or cable can pretend to be a keyboard and type commands. Blocking devices you have not allowed stops that."),
        i18n("Every website you visit is looked up first. Encrypted lookups keep that list private from the network you are on."),
        i18n("Updates fix weaknesses that attackers already know about. Automatic updates install them without you having to remember."),
        i18n("Hardening and app confinement limit what a misbehaving app can reach on this computer."),
        i18n("Secure Boot checks that the software starting this computer has not been tampered with.")
    ]
    // A tile's status: not checked yet (idle), waiting (running, later), or its result.
    function tileKind(i) {
        if (phase === "idle" || phase === "running" && i > step) return "waiting";
        return results[i].kind;
    }
    function tileLine(i) {
        if (phase === "idle") return i18n("Not checked yet");
        if (phase === "running" && i > step) return i18n("Waiting");
        return results[i].line;
    }
    function gradeWord() {
        const s = store.score;
        return s < 0 ? i18n("Not known") : s >= 80 ? i18n("Good") : s >= 50 ? i18n("Fair") : i18n("Needs work");
    }
    // Where tile i sits on Home (w by h): idle and done, two rows of three under the hero or the
    // score; running, a 3 by 3 grid where the current check takes 2 by 2, moving clockwise from
    // the top left, and the others fill the free cells in check order.
    function tileRect(i, w, h) {
        const g = tokens.gutter, gap = tokens.tileGap, gw = w - 2 * g, gh = h - 128 - g;
        const cw = (gw - 2 * gap) / 3;
        if (phase === "running") {
            const ch = (gh - 2 * gap) / 3;
            const c = [[0, 0], [1, 0], [1, 1], [0, 1], [0, 0], [1, 0]][step];
            if (i === step) return { x: g + c[0] * (cw + gap), y: g + c[1] * (ch + gap), w: 2 * cw + gap, h: 2 * ch + gap };
            const free = [];
            for (let r = 0; r < 3; r++)
                for (let col = 0; col < 3; col++)
                    if (col < c[0] || col > c[0] + 1 || r < c[1] || r > c[1] + 1) free.push([col, r]);
            const k = free[i < step ? i : i - 1];
            return { x: g + k[0] * (cw + gap), y: g + k[1] * (ch + gap), w: cw, h: ch };
        }
        const top = g + (phase === "done" ? 136 : tokens.heroHeight) + gap;
        const th = (gh - (top - g) - gap) / 2;
        return { x: g + (i % 3) * (cw + gap), y: top + Math.floor(i / 3) * (th + gap), w: cw, h: th };
    }

    implicitHeight: compact.implicitHeight + 2 * tokens.space4

    // In its own window (plasmawindowed) there is no "popup opened": read everything when shown,
    // and again each time the window is shown again. The popup reads when it opens (main.qml).
    Component.onCompleted: if (store.windowed) store.refreshAll()
    onLiveChanged: if (view.live && view.store.windowed) view.store.refreshAll()

    function known(o) { return o !== undefined && Object.keys(o).length > 0; }
    function when(iso) {
        if (!iso) return "";
        const d = new Date(iso);
        return isNaN(d.getTime()) ? iso : d.toLocaleString(Qt.locale(), Locale.ShortFormat);
    }
    function definitionsText() {
        const s = store.avStatus;
        if (!known(s)) return i18n("File scan status is not available right now.");
        if (s.engine === "missing") return i18n("The file scanner is not installed.");
        if (s.signatures !== "present") return i18n("Scan definitions have not been downloaded yet.");
        return i18n("Scan definitions from %1", when(s.signatures_updated));
    }
    function lastScanText() {
        const s = store.avStatus;
        if (!s.last_scan) return i18n("No scan yet.");
        const result = { clean: i18n("nothing harmful found"),
                         infected: i18np("%1 harmful file found", "%1 harmful files found", parseInt(s.last_scan_infected || "1", 10)),
                         incomplete: i18n("some files could not be read"),
                         error: i18n("the scan could not finish") }[s.last_scan_result] || s.last_scan_result;
        return i18n("Last scan %1: %2", when(s.last_scan), result);
    }
    function fix(item) {
        if (item.fix === "firewall-home") store.setFirewallMode("home");
        else if (item.fix === "dns-on") store.setDns("opportunistic");
        else if (item.fix === "usb-on") confirmUsb.open();
    }
    // The line under the Settings tabs: what the tab shown is about, or that it could not be read.
    function pageNote() {
        if (page === 1) return definitionsText();
        if (page === 2) return !known(store.firewall) ? i18n("Firewall status is not available right now.")
            : store.firewall.running === "no" ? i18n("The firewall is not running.")
            : i18n("Choose how this computer shows itself on the network you are on.");
        if (page === 3) return !known(store.dns) ? i18n("Encrypted DNS status is not available right now.")
            : i18n("Keeps the websites you look up private from the network you are on.");
        if (page === 4) return !known(store.usb) ? i18n("The USB device setting is not available right now.")
            : i18n("Stops USB devices you have not allowed from working on this computer.");
        return "";
    }

    // A muted line of explanation.
    component Note: Line {
        color: view.tokens.textSecondary
        font.pixelSize: view.tokens.typeCaption
    }
    // A small capitalised heading over a list.
    component Overline: Line {
        color: view.tokens.overline
        font.pixelSize: view.tokens.typeOverline
        font.weight: view.tokens.weightBold
        font.letterSpacing: view.tokens.overlineSpacing
        font.capitalization: Font.AllUppercase
    }
    // What happened after a change; closed with its cross.
    component Message: RowLayout {
        visible: view.store.message !== ""
        spacing: view.tokens.space2
        Kit.StatusDot {
            tokens: view.tokens
            status: view.store.messageOk ? "ok" : "attn"
        }
        Note {
            Layout.fillWidth: true
            text: view.store.message
            maximumLineCount: 3
            elide: Text.ElideRight
        }
        CloseButton {
            Layout.preferredWidth: 28
            Layout.preferredHeight: 28
            onClicked: view.store.message = ""
        }
    }
    // A round-cornered square with a cross: closes a sheet or a message.
    component CloseButton: T.AbstractButton {
        id: closeControl
        implicitWidth: 36
        implicitHeight: 36
        hoverEnabled: true
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: i18n("Close")
        Keys.onReturnPressed: closeControl.clicked()
        Keys.onEnterPressed: closeControl.clicked()
        background: Rectangle {
            radius: view.tokens.radiusButton
            color: closeControl.hovered ? view.tokens.chipFill : view.tokens.transparent
            border.width: closeControl.visualFocus ? 2 : 0
            border.color: view.tokens.focusRing
        }
        contentItem: Item {
            Kirigami.Icon {
                anchors.centerIn: parent
                width: Math.round(closeControl.width / 2)
                height: width
                source: "window-close"
                isMask: true
                color: view.tokens.textSecondary
            }
        }
    }
    // A glass row of the Settings sheet: a title and a line under it, its controls at the right.
    component SettingRow: Item {
        id: settingRow
        property string title
        property string subtitle
        default property alias trailing: rowTrailing.data
        width: parent ? parent.width : 0
        implicitHeight: Math.max(60, rowText.implicitHeight + 2 * view.tokens.space3)
        Rectangle {
            anchors.fill: parent
            radius: view.tokens.radiusList
            color: view.tokens.glassBottom
            border.color: view.tokens.glassBorder
        }
        ColumnLayout {
            id: rowText
            anchors.left: parent.left
            anchors.leftMargin: view.tokens.space4
            anchors.right: rowTrailing.left
            anchors.rightMargin: view.tokens.space4
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Line {
                Layout.fillWidth: true
                text: settingRow.title
                font.pixelSize: view.tokens.typeBodySmall
                font.weight: view.tokens.weightSemi
                wrapMode: Text.NoWrap
                elide: Text.ElideMiddle
            }
            Note {
                Layout.fillWidth: true
                visible: text !== ""
                text: settingRow.subtitle
            }
        }
        Row {
            id: rowTrailing
            anchors.right: parent.right
            anchors.rightMargin: view.tokens.space4
            anchors.verticalCenter: parent.verticalCenter
            spacing: view.tokens.space2
        }
    }
    // One option of a choice (Home or Public; Off, Standard or Strict) as a glass row: its name,
    // what it means, and a round mark, filled on the current one. Tab reaches it, Enter or Space picks it.
    component ChoiceRow: T.AbstractButton {
        id: choice
        property string description
        property bool current: false
        width: parent ? parent.width : 0
        implicitHeight: Math.max(60, choiceText.implicitHeight + 2 * view.tokens.space3)
        hoverEnabled: true
        activeFocusOnTab: true
        opacity: enabled ? 1 : 0.45
        Accessible.role: Accessible.RadioButton
        Accessible.name: text
        Accessible.description: description
        Accessible.checked: current
        Keys.onReturnPressed: choice.clicked()
        Keys.onEnterPressed: choice.clicked()
        background: Rectangle {
            radius: view.tokens.radiusList
            color: choice.current || choice.hovered ? view.tokens.glassTop : view.tokens.glassBottom
            border.width: choice.visualFocus ? 2 : 1
            border.color: choice.visualFocus ? view.tokens.focusRing
                : choice.current ? view.tokens.glassBorderHover : view.tokens.glassBorder
        }
        contentItem: Item {
            ColumnLayout {
                id: choiceText
                anchors.left: parent.left
                anchors.leftMargin: view.tokens.space4
                anchors.right: choiceMark.left
                anchors.rightMargin: view.tokens.space4
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2
                Line {
                    Layout.fillWidth: true
                    text: choice.text
                    font.pixelSize: view.tokens.typeBodySmall
                    font.weight: view.tokens.weightSemi
                }
                Note {
                    Layout.fillWidth: true
                    text: choice.description
                }
            }
            Item {
                id: choiceMark
                width: 22
                height: 22
                anchors.right: parent.right
                anchors.rightMargin: view.tokens.space4
                anchors.verticalCenter: parent.verticalCenter
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    visible: !choice.current
                    color: view.tokens.transparent
                    border.width: 2
                    border.color: view.tokens.chipBorder
                }
                Kit.Fill {
                    anchors.fill: parent
                    radius: width / 2
                    angle: 135
                    visible: choice.current
                    colors: view.tokens.accentGradient
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: 8
                    height: 8
                    radius: 4
                    visible: choice.current
                    color: view.tokens.white
                }
            }
        }
    }

    // A line of text in the Novrin look.
    component Line: Text {
        color: view.tokens.textPrimary
        font.family: view.tokens.fontFamily
        font.pixelSize: view.tokens.typeRow
        wrapMode: Text.Wrap
    }
    // A rounded button: the accent gradient when primary, glass otherwise.
    component PillButton: T.AbstractButton {
        id: pill
        property bool primary: false
        implicitHeight: 36
        implicitWidth: pillLabel.implicitWidth + 2 * view.tokens.space4
        hoverEnabled: true
        activeFocusOnTab: true
        opacity: enabled ? 1 : 0.45
        Accessible.role: Accessible.Button
        Accessible.name: text
        Keys.onReturnPressed: pill.clicked()
        Keys.onEnterPressed: pill.clicked()
        background: Item {
            Kit.Fill {
                anchors.fill: parent
                radius: view.tokens.radiusButton
                angle: 135
                colors: view.tokens.accentGradient
                visible: pill.primary
            }
            Rectangle {
                anchors.fill: parent
                radius: view.tokens.radiusButton
                visible: !pill.primary
                color: pill.hovered ? view.tokens.chipBorder : view.tokens.chipFill
                border.color: view.tokens.chipBorder
            }
            Rectangle {  // the focus ring
                anchors.fill: parent
                anchors.margins: -3
                radius: view.tokens.radiusButton + 3
                color: view.tokens.transparent
                border.width: 2
                border.color: view.tokens.focusRing
                visible: pill.visualFocus
            }
        }
        contentItem: Text {
            id: pillLabel
            text: pill.text
            color: view.tokens.white
            font.family: view.tokens.fontFamily
            font.pixelSize: view.tokens.typeButton
            font.weight: view.tokens.weightSemi
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }
    // A button of the rail: a 40px rounded square with an icon, the accent bar at its left when selected.
    component RailButton: T.AbstractButton {
        id: railButton
        property bool selected: false
        implicitWidth: 64
        implicitHeight: 40
        hoverEnabled: true
        activeFocusOnTab: !view.sheetOpen  // the Tab order stays inside an open sheet
        Accessible.role: Accessible.Button
        Accessible.name: text
        Keys.onReturnPressed: railButton.clicked()
        Keys.onEnterPressed: railButton.clicked()
        background: Item {
            Kit.Fill {
                y: 10
                width: 3
                height: 20
                radius: 1.5
                visible: railButton.selected
                colors: view.tokens.accentGradient
            }
            Rectangle {
                x: 12
                width: 40
                height: 40
                radius: view.tokens.radiusButton
                color: railButton.selected ? view.tokens.chipFill
                    : railButton.hovered ? view.tokens.glassBottom : view.tokens.transparent
            }
            Rectangle {  // the focus ring
                x: 10
                y: -2
                width: 44
                height: 44
                radius: view.tokens.radiusButton + 2
                color: view.tokens.transparent
                border.width: 2
                border.color: view.tokens.focusRing
                visible: railButton.visualFocus
            }
        }
        contentItem: Item {
            Kirigami.Icon {
                x: 22
                y: 10
                width: 20
                height: 20
                source: railButton.icon.name
                isMask: true
                color: railButton.selected ? view.tokens.textPrimary : view.tokens.textTertiary
            }
        }
    }

    // ===== Tray popup: compact ==========================================================
    // The score ring, the grade and what needs attention; Check and Open Novrin Shield. Sized to
    // its content (implicitHeight above; main.qml's popup height).
    Item {
        anchors.fill: parent
        visible: !view.appMode
        Kit.NovrinBackdrop { anchors.fill: parent; tokens: view.tokens; live: view.live }
        ColumnLayout {
            id: compact
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: view.tokens.space4
            spacing: view.tokens.space4
            RowLayout {
                Layout.fillWidth: true
                spacing: view.tokens.space4
                Kit.ScoreRing {
                    Layout.preferredWidth: diameter
                    Layout.preferredHeight: diameter
                    tokens: view.tokens
                    diameter: 76
                    score: view.store.score
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: view.tokens.space1
                    Line {
                        Layout.fillWidth: true
                        text: view.gradeWord()
                        color: view.store.score < 0 ? view.tokens.textPrimary
                            : view.store.score >= 80 ? view.tokens.statusOk : view.tokens.statusAttention
                        font.pixelSize: view.tokens.typeHeadline
                        font.weight: view.tokens.weightBold
                        wrapMode: Text.NoWrap
                        elide: Text.ElideRight
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: view.tokens.space2
                        Kit.StatusDot {
                            tokens: view.tokens
                            status: view.checking || !view.answeredAll ? "connecting" : view.attentionCount > 0 ? "attn" : "ok"
                            pulse: view.checking || !view.answeredAll
                            live: view.live
                        }
                        Line {
                            Layout.fillWidth: true
                            text: view.popupLine()
                            color: view.tokens.textSecondary
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        visible: !view.checking && view.answeredAll && view.unknownCount > 0
                        spacing: view.tokens.space2
                        Kit.StatusDot {
                            tokens: view.tokens
                            status: "unknown"
                        }
                        Line {
                            Layout.fillWidth: true
                            text: i18np("%1 couldn't be checked", "%1 couldn't be checked", view.unknownCount)
                            color: view.tokens.textSecondary
                        }
                    }
                }
            }
            Message { Layout.fillWidth: true }
            RowLayout {
                Layout.fillWidth: true
                spacing: view.tokens.space2
                PillButton {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    primary: true
                    text: view.checking ? i18n("Checking…") : i18n("Check")
                    enabled: !view.checking
                    onClicked: view.checkUp()
                }
                PillButton {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    text: i18n("Open Novrin Shield")
                    onClicked: {
                        view.store.openWindow();
                        view.store.expanded = false;
                    }
                }
            }
        }
    }

    // ===== Window: the app ==============================================================
    Item {
        id: app
        anchors.fill: parent
        visible: view.appMode
        Kit.NovrinBackdrop { anchors.fill: parent; tokens: view.tokens; live: view.live; animated: view.appMode }

        // --- Rail: the app's icon, Home and Settings; Refresh at the bottom ------------------
        Item {
            id: rail
            width: 64
            height: parent.height
            Rectangle {
                anchors.fill: parent
                color: view.tokens.glassBottom
            }
            Rectangle {
                anchors.right: parent.right
                width: 1
                height: parent.height
                color: view.tokens.hairline
            }
            Image {  // the app's emblem: the shield in the brand's blue to teal
                x: 12
                y: view.tokens.space5
                width: 40
                height: 40
                sourceSize: Qt.size(80, 80)
                source: view.img("emblem-shield")
            }
            Column {
                y: 96
                width: parent.width
                spacing: view.tokens.space2
                RailButton {
                    width: rail.width
                    text: i18n("Home")
                    icon.name: "go-home"
                    selected: view.page === 0
                    onClicked: view.page = 0
                }
                RailButton {
                    id: settingsButton
                    width: rail.width
                    text: i18n("Settings")
                    icon.name: "configure"
                    selected: view.page > 0
                    onClicked: if (view.page === 0) view.openSettings(settingsButton)
                }
            }
            RailButton {
                y: rail.height - height - view.tokens.space5
                width: rail.width
                text: i18n("Refresh")
                icon.name: "view-refresh"
                onClicked: view.store.refreshAll()
            }
        }

        // --- Home: the check-up -------------------------------------------------------------
        Item {
            id: home
            x: rail.width
            width: parent.width - rail.width
            height: parent.height
            enabled: !view.sheetOpen  // nothing behind a sheet takes the keyboard
            readonly property real gridWidth: width - 2 * view.tokens.gutter
            readonly property real actionTop: height - 128

            // Idle: what the check-up looks at.
            Kit.HeroCard {
                x: view.tokens.gutter
                y: view.tokens.gutter
                width: home.gridWidth
                height: view.tokens.heroHeight
                visible: view.phase === "idle"
                tokens: view.tokens
                live: view.live && visible
                mode: "off"
                emblem: view.img("emblem-shield")
                overline: i18n("Not checked yet")
                headline: i18n("Check-up")
                subline: i18n("Looks at the firewall, USB devices, DNS, updates, hardening and Secure Boot.")
                detail: view.store.score >= 0 ? i18n("Last score: %1 of 100", view.store.score)
                    : i18n("It takes a few seconds and changes nothing.")
            }

            // Done: the score and what needs a look.
            Kit.GlassTile {
                id: summary
                x: view.tokens.gutter
                y: view.tokens.gutter
                width: home.gridWidth
                height: 136
                visible: view.phase === "done"
                tokens: view.tokens
                Accessible.name: i18n("Check-up result")
                Kit.ScoreRing {
                    id: scoreRing
                    anchors.left: parent.left
                    anchors.leftMargin: view.tokens.space2
                    anchors.verticalCenter: parent.verticalCenter
                    tokens: view.tokens
                    diameter: 100
                    score: view.store.score
                    grade: view.gradeWord()
                    caption: i18n("Check-up done")
                }
                Column {
                    anchors.left: scoreRing.right
                    anchors.leftMargin: view.tokens.space7
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: view.tokens.space2
                    Row {
                        spacing: view.tokens.space2
                        Kit.StatusDot {
                            anchors.verticalCenter: parent.verticalCenter
                            tokens: view.tokens
                            status: view.attentionCount > 0 ? "attn" : "ok"
                        }
                        Line {
                            text: view.attentionCount > 0
                                ? i18np("%1 needs attention", "%1 need attention", view.attentionCount)
                                : i18n("Nothing needs attention")
                            font.pixelSize: view.tokens.typeBody
                            font.weight: view.tokens.weightSemi
                        }
                    }
                    Row {
                        visible: view.unknownCount > 0
                        spacing: view.tokens.space2
                        Kit.StatusDot {
                            anchors.verticalCenter: parent.verticalCenter
                            tokens: view.tokens
                            status: "unknown"
                        }
                        Line {
                            text: i18np("%1 couldn't be checked", "%1 couldn't be checked", view.unknownCount)
                            color: view.tokens.textSecondary
                        }
                    }
                    Line {
                        text: i18n("Click a tile for the details.")
                        color: view.tokens.textTertiary
                        font.pixelSize: view.tokens.typeCaption
                    }
                }
            }

            // The six checks: under the hero (idle), moving round the grid (running), the results (done).
            Repeater {
                model: view.checks
                delegate: Kit.GlassTile {
                    id: tile
                    required property var modelData
                    required property int index
                    readonly property bool active: view.phase === "running" && index === view.step
                    readonly property var place: view.tileRect(index, home.width, home.height)
                    x: place.x
                    y: place.y
                    width: place.w
                    height: place.h
                    z: active ? 1 : 0
                    Behavior on x { NumberAnimation { duration: view.tokens.durationLayout; easing.type: view.tokens.easeSpring } }
                    Behavior on y { NumberAnimation { duration: view.tokens.durationLayout; easing.type: view.tokens.easeSpring } }
                    Behavior on width { NumberAnimation { duration: view.tokens.durationLayout; easing.type: view.tokens.easeSpring } }
                    Behavior on height { NumberAnimation { duration: view.tokens.durationLayout; easing.type: view.tokens.easeSpring } }
                    tokens: view.tokens
                    accent: active
                    palette: view.tokens.paletteBrand
                    title: active ? "" : modelData.name
                    emblem: active ? "" : view.img(modelData.emblem)
                    status: active ? "" : view.tileLine(index)
                    statusKind: active ? "" : view.tileKind(index)
                    opacity: view.phase === "running" && index > view.step ? view.tokens.waitingOpacity : 1
                    interactive: view.phase === "done"
                    onClicked: view.openDetail(index, tile)
                    Accessible.name: active ? i18n("Checking %1", modelData.name) : modelData.name

                    // The check being looked at: its number, its name and its item lines.
                    Item {
                        anchors.fill: parent
                        visible: tile.active
                        Text {
                            id: stepLine
                            x: view.tokens.space3
                            y: view.tokens.space3
                            text: i18n("Check %1 of %2", tile.index + 1, view.checks.length).toUpperCase()
                            color: view.tokens.white
                            opacity: 0.85
                            font.family: view.tokens.fontFamily
                            font.pixelSize: view.tokens.typeOverline
                            font.weight: view.tokens.weightBold
                            font.letterSpacing: view.tokens.overlineSpacing
                        }
                        Text {
                            id: stepHeadline
                            x: view.tokens.space3
                            anchors.top: stepLine.bottom
                            anchors.topMargin: view.tokens.space2
                            width: parent.width - bigEmblem.width - 3 * view.tokens.space5
                            text: i18n("Checking %1…", tile.modelData.name)
                            color: view.tokens.white
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            font.family: view.tokens.fontFamily
                            font.pixelSize: view.tokens.typeHeroTitle
                            font.weight: view.tokens.weightBold
                        }
                        Column {
                            x: view.tokens.space3
                            anchors.top: stepHeadline.bottom
                            anchors.topMargin: view.tokens.space5
                            spacing: view.tokens.space2
                            Repeater {
                                model: tile.modelData.items
                                delegate: Rectangle {
                                    required property string modelData
                                    width: 260
                                    height: 32
                                    radius: view.tokens.radiusRow
                                    color: view.tokens.chipFill
                                    border.color: view.tokens.chipBorder
                                    Kit.StatusDot {
                                        x: view.tokens.space3
                                        anchors.verticalCenter: parent.verticalCenter
                                        tokens: view.tokens
                                        status: "connecting"
                                        pulse: true
                                        live: view.live && tile.active
                                    }
                                    Line {
                                        x: view.tokens.space6
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - x - view.tokens.space3
                                        text: parent.modelData
                                        elide: Text.ElideRight
                                        wrapMode: Text.NoWrap
                                    }
                                }
                            }
                        }
                        Image {
                            id: bigEmblem
                            anchors.right: parent.right
                            anchors.rightMargin: view.tokens.space5
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(parent.height * 0.62, 180)
                            height: width
                            sourceSize: Qt.size(360, 360)
                            source: view.img(tile.modelData.emblem)
                            smooth: true
                        }
                    }
                }
            }

            // The action bar: what happened after a change, and the round button.
            Message {
                x: view.tokens.gutter
                y: home.actionTop + (128 - height) / 2
                width: home.gridWidth / 2 - 80
            }
            Kit.RoundAction {
                x: (home.width - width) / 2
                y: home.actionTop + (128 - height) / 2
                tokens: view.tokens
                live: view.live && visible
                activeFocusOnTab: true
                mode: view.phase === "running" ? "connecting" : view.phase === "done" ? "connected" : "idle"
                progress: view.phase === "running" ? (view.step + 0.5) / view.checks.length : view.phase === "done" ? 1 : 0
                text: view.phase === "running" ? i18n("Stop") : view.phase === "done" ? i18n("Check again") : i18n("Check")
                Keys.onReturnPressed: clicked()
                Keys.onEnterPressed: clicked()
                onClicked: {
                    if (view.phase === "running") view.stopCheckUp();
                    else view.checkUp();
                }
            }
        }

        // The details of one check, over Home: what was found, why it matters, its fix.
        Item {
            id: detailSheet
            readonly property var shown: view.detail >= 0 ? view.results[view.detail] : view.result("unknown", "", "")
            readonly property int which: Math.max(0, view.detail)
            x: rail.width
            width: parent.width - rail.width
            height: parent.height
            z: 2
            visible: opacity > 0
            opacity: view.detail >= 0 ? 1 : 0
            onOpacityChanged: if (opacity === 1) closeButton.forceActiveFocus()
            Behavior on opacity { NumberAnimation { duration: view.tokens.durationFade; easing.type: Easing.OutCubic } }
            Rectangle {
                anchors.fill: parent
                color: view.tokens.scrim
                MouseArea { anchors.fill: parent; onClicked: view.detail = -1 }
            }
            Item {
                id: panel
                width: 480
                height: sheetBody.implicitHeight + 68 + view.tokens.space5
                anchors.centerIn: parent
                MouseArea { anchors.fill: parent }  // clicks on the panel stay on it
                Kit.Fill {
                    anchors.fill: parent
                    radius: view.tokens.radiusSheet
                    angle: 165
                    colors: view.tokens.heroOff
                    glow: view.tokens.heroOffGlow
                    glowX: 0.1
                    glowY: 0
                    glowRadius: 0.8
                }
                Rectangle {
                    anchors.fill: parent
                    radius: view.tokens.radiusSheet
                    color: view.tokens.transparent
                    border.color: view.tokens.glassBorder
                }
                Image {
                    x: view.tokens.space5
                    y: view.tokens.space5 - 4
                    width: 36
                    height: 36
                    sourceSize: Qt.size(72, 72)
                    source: view.img(view.checks[detailSheet.which].emblem)
                }
                Line {
                    x: view.tokens.space5 + 48
                    y: view.tokens.space5
                    width: panel.width - x - view.tokens.space5 - 40
                    text: view.checks[detailSheet.which].name
                    font.pixelSize: view.tokens.typeHeadline
                    font.weight: view.tokens.weightBold
                    elide: Text.ElideRight
                    wrapMode: Text.NoWrap
                }
                T.AbstractButton {
                    id: closeButton
                    x: panel.width - view.tokens.space4 - width
                    y: view.tokens.space4
                    width: 36
                    height: 36
                    hoverEnabled: true
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: i18n("Close")
                    Keys.onReturnPressed: closeButton.clicked()
                    Keys.onEnterPressed: closeButton.clicked()
                    onClicked: view.detail = -1
                    background: Rectangle {
                        radius: view.tokens.radiusButton
                        color: closeButton.hovered ? view.tokens.chipFill : view.tokens.transparent
                        border.width: closeButton.visualFocus ? 2 : 0
                        border.color: view.tokens.focusRing
                    }
                    contentItem: Item {
                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: 18
                            height: 18
                            source: "window-close"
                            isMask: true
                            color: view.tokens.textSecondary
                        }
                    }
                }
                Column {
                    id: sheetBody
                    x: view.tokens.space5
                    y: 68
                    width: panel.width - 2 * view.tokens.space5
                    spacing: view.tokens.space3
                    Row {
                        spacing: view.tokens.space2
                        Kit.StatusDot {
                            anchors.verticalCenter: parent.verticalCenter
                            tokens: view.tokens
                            status: detailSheet.shown.kind
                        }
                        Line {
                            text: detailSheet.shown.line
                            font.weight: view.tokens.weightSemi
                        }
                    }
                    Line {
                        text: i18n("What was found")
                        color: view.tokens.overline
                        font.pixelSize: view.tokens.typeOverline
                        font.weight: view.tokens.weightBold
                    }
                    Line {
                        width: parent.width
                        text: detailSheet.shown.found
                        color: view.tokens.textSecondary
                    }
                    Line {
                        text: i18n("Why it matters")
                        color: view.tokens.overline
                        font.pixelSize: view.tokens.typeOverline
                        font.weight: view.tokens.weightBold
                    }
                    Line {
                        width: parent.width
                        text: view.why[detailSheet.which]
                        color: view.tokens.textSecondary
                    }
                    PillButton {
                        visible: detailSheet.shown.fix !== ""
                        primary: true
                        text: detailSheet.shown.label
                        enabled: !view.busy
                        onClicked: view.fix(detailSheet.shown)
                    }
                }
            }
        }

        // --- Settings: a sheet over Home with four tabs: file scans, the firewall, encrypted DNS
        // and USB devices. Its height follows the tab shown, up to the content area.
        Item {
            id: settingsSheet
            x: rail.width
            width: parent.width - rail.width
            height: parent.height
            z: 3
            visible: opacity > 0
            opacity: view.page > 0 ? 1 : 0
            onOpacityChanged: if (opacity === 1) settingsClose.forceActiveFocus()
            Behavior on opacity { NumberAnimation { duration: view.tokens.durationFade; easing.type: Easing.OutCubic } }
            Rectangle {
                anchors.fill: parent
                color: view.tokens.scrim
                MouseArea { anchors.fill: parent; onClicked: view.page = 0 }
            }
            Item {
                id: settingsPanel
                width: Math.min(640, settingsSheet.width - 2 * view.tokens.gutter)
                height: Math.min(settingsSheet.height - 2 * view.tokens.gutter,
                                 68 + settingsLayout.implicitHeight + view.tokens.space5)
                anchors.centerIn: parent
                MouseArea { anchors.fill: parent }  // clicks on the panel stay on it
                Kit.Fill {
                    anchors.fill: parent
                    radius: view.tokens.radiusSheet
                    angle: 165
                    colors: view.tokens.heroOff
                    glow: view.tokens.heroOffGlow
                    glowX: 0.1
                    glowY: 0
                    glowRadius: 0.8
                }
                Rectangle {
                    anchors.fill: parent
                    radius: view.tokens.radiusSheet
                    color: view.tokens.transparent
                    border.color: view.tokens.glassBorder
                }
                Line {
                    x: view.tokens.space5
                    y: view.tokens.space5
                    width: settingsPanel.width - 2 * view.tokens.space5 - 40
                    text: i18n("Settings")
                    font.pixelSize: view.tokens.typeHeadline
                    font.weight: view.tokens.weightBold
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                }
                CloseButton {
                    id: settingsClose
                    x: settingsPanel.width - view.tokens.space4 - width
                    y: view.tokens.space4
                    onClicked: view.page = 0
                }
                ColumnLayout {
                    id: settingsLayout
                    x: view.tokens.space5
                    y: 68
                    width: settingsPanel.width - 2 * view.tokens.space5
                    height: settingsPanel.height - 68 - view.tokens.space5
                    spacing: view.tokens.space3
                    Row {
                        spacing: view.tokens.space2
                        Repeater {
                            model: view.pages
                            delegate: PillButton {
                                required property var modelData
                                required property int index
                                text: modelData.title
                                primary: view.page === index + 1
                                Accessible.role: Accessible.PageTab
                                Accessible.selected: primary
                                onClicked: view.page = index + 1
                            }
                        }
                    }
                    Message { Layout.fillWidth: true }
                    Note {
                        Layout.fillWidth: true
                        text: view.pageNote()
                    }
                    Flickable {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredHeight: pagesBody.implicitHeight
                        contentHeight: pagesBody.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        clip: true
                        Column {
                            id: pagesBody
                            width: parent.width
                            spacing: view.tokens.space2

                            // --- File scans: scan now, new downloads, the quarantine ---------
                            SettingRow {
                                visible: view.page === 1
                                title: i18n("Scan files")
                                subtitle: view.store.scanning !== "" ? i18n("Scanning… you can keep working.") : view.lastScanText()
                                PillButton {
                                    primary: true
                                    text: view.store.scanning === "quick" ? i18n("Scanning…") : i18n("Quick scan")
                                    enabled: view.store.scanning === ""
                                    onClicked: view.store.scan("quick")
                                }
                                PillButton {
                                    text: view.store.scanning === "full" ? i18n("Scanning…") : i18n("Full scan")
                                    enabled: view.store.scanning === ""
                                    onClicked: view.store.scan("full")
                                }
                            }
                            SettingRow {
                                visible: view.page === 1
                                title: i18n("Check new downloads")
                                subtitle: i18n("Each file is checked as it arrives in Downloads.")
                                Kit.NovrinSwitch {
                                    tokens: view.tokens
                                    activeFocusOnTab: true
                                    text: i18n("Check new downloads")
                                    checked: view.store.avStatus.realtime === "on"
                                    enabled: !view.busy
                                    onToggled: {
                                        const want = checked;
                                        checked = Qt.binding(() => view.store.avStatus.realtime === "on");
                                        view.store.setRealtime(want);
                                    }
                                }
                            }
                            Overline {
                                visible: view.page === 1
                                topPadding: view.tokens.space3
                                text: view.store.quarantine.length > 0
                                    ? i18n("Quarantine · %1", view.store.quarantine.length) : i18n("Quarantine")
                            }
                            SettingRow {
                                visible: view.page === 1 && view.store.quarantine.length === 0
                                title: i18n("Nothing in quarantine.")
                                subtitle: i18n("Files a scan finds harmful are moved here.")
                            }
                            Repeater {
                                model: view.page === 1 ? view.store.quarantine : []
                                delegate: SettingRow {
                                    required property var modelData
                                    title: modelData.path.slice(modelData.path.lastIndexOf("/") + 1)
                                    subtitle: i18n("%1  ·  %2", modelData.threat, view.when(modelData.date))
                                    PillButton {
                                        text: i18n("Restore")
                                        enabled: !view.busy
                                        onClicked: view.store.restore(modelData.id)
                                    }
                                    PillButton {
                                        text: i18n("Delete…")
                                        enabled: !view.busy
                                        onClicked: {
                                            confirmDelete.entry = modelData;
                                            confirmDelete.open();
                                        }
                                    }
                                }
                            }

                            // --- Firewall: Home or Public, and open Wi-Fi ------------------------
                            ChoiceRow {
                                visible: view.page === 2
                                text: i18n("Home")
                                description: i18n("Home: devices you trust on this network can find this computer.")
                                current: view.store.firewall.mode === "home"
                                enabled: !view.busy
                                onClicked: if (!current) view.store.setFirewallMode("home")
                            }
                            ChoiceRow {
                                visible: view.page === 2
                                text: i18n("Public")
                                description: i18n("Public: other devices on this network cannot see or reach this computer.")
                                current: view.store.firewall.mode === "public"
                                enabled: !view.busy
                                onClicked: if (!current) view.store.setFirewallMode("public")
                            }
                            Overline {
                                visible: view.page === 2
                                topPadding: view.tokens.space3
                                text: i18n("Open Wi-Fi")
                            }
                            SettingRow {
                                visible: view.page === 2
                                title: i18n("Use Public mode on open Wi-Fi")
                                subtitle: i18n("Networks without a password are shared with strangers, so this computer hides itself on them.")
                                Kit.NovrinSwitch {
                                    tokens: view.tokens
                                    activeFocusOnTab: true
                                    text: i18n("Use Public mode on open Wi-Fi")
                                    checked: view.store.firewall.open_wifi !== "off"
                                    enabled: !view.busy
                                    onToggled: {
                                        const want = checked;
                                        checked = Qt.binding(() => view.store.firewall.open_wifi !== "off");
                                        view.store.setOpenWifi(want);
                                    }
                                }
                            }

                            // --- Encrypted DNS: Off, Standard or Strict ----------------------------
                            ChoiceRow {
                                visible: view.page === 3
                                text: i18n("Off")
                                description: i18n("Your network can see which websites you look up.")
                                current: view.store.dns.mode === "off"
                                enabled: !view.busy
                                onClicked: if (!current) view.store.setDns("off")
                            }
                            ChoiceRow {
                                visible: view.page === 3
                                text: i18n("Standard")
                                description: i18n("Website lookups are private whenever the network allows it.")
                                current: view.store.dns.mode === "opportunistic"
                                enabled: !view.busy
                                onClicked: if (!current) view.store.setDns("opportunistic")
                            }
                            ChoiceRow {
                                visible: view.page === 3
                                text: i18n("Strict")
                                description: i18n("Website lookups are always private. If the private service cannot be reached, websites will not load. Some VPNs' own DNS may stop resolving names.")
                                current: view.store.dns.mode === "strict"
                                enabled: !view.busy
                                onClicked: if (!current) view.store.setDns("strict")
                            }

                            // --- USB devices: block unknown ones, and those blocked -----------------
                            SettingRow {
                                visible: view.page === 4
                                title: i18n("Block unknown USB devices")
                                subtitle: i18n("Devices plugged in when you turn this on keep working.")
                                Kit.NovrinSwitch {
                                    tokens: view.tokens
                                    activeFocusOnTab: true
                                    text: i18n("Blocks unknown USB devices")
                                    checked: view.store.usb.protection === "on"
                                    enabled: !view.busy
                                    onToggled: {
                                        const want = checked;
                                        checked = Qt.binding(() => view.store.usb.protection === "on");
                                        if (want) confirmUsb.open();
                                        else view.store.setUsb(false);
                                    }
                                }
                            }
                            Overline {
                                visible: view.page === 4 && view.store.usb.protection === "on"
                                topPadding: view.tokens.space3
                                text: i18n("Blocked devices")
                            }
                            SettingRow {
                                visible: view.page === 4 && view.store.usb.protection === "on" && view.store.usbBlocked.length === 0
                                title: i18n("No blocked devices")
                                subtitle: i18n("A device you have not allowed shows up here when it is plugged in.")
                            }
                            Repeater {
                                model: view.page === 4 && view.store.usb.protection === "on" ? view.store.usbBlocked : []
                                delegate: SettingRow {
                                    required property var modelData
                                    title: modelData.name !== "" ? modelData.name : i18n("Unnamed USB device")
                                    subtitle: modelData.product
                                    PillButton {
                                        text: i18n("Allow")
                                        enabled: !view.busy
                                        onClicked: view.store.allowUsb(modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // The only place a quarantined file is deleted: after the person confirms it.
    Kirigami.PromptDialog {
        id: confirmDelete
        property var entry: null
        title: i18n("Delete this file for good?")
        subtitle: entry ? i18n("%1 (%2) will be deleted. This cannot be undone.", entry.path, entry.threat) : ""
        standardButtons: Kirigami.Dialog.NoButton
        customFooterActions: [
            Kirigami.Action {
                text: i18n("Cancel")
                icon.name: "dialog-cancel"
                onTriggered: confirmDelete.reject()
            },
            Kirigami.Action {
                text: i18n("Delete")
                icon.name: "edit-delete"
                enabled: !view.busy
                onTriggered: confirmDelete.accept()
            }
        ]
        onAccepted: {
            if (confirmDelete.entry) view.store.deleteForGood(confirmDelete.entry.id);
        }
    }

    // The only place blocking unknown USB devices is turned on: after the person reads what it does.
    Kirigami.PromptDialog {
        id: confirmUsb
        title: i18n("Block unknown USB devices?")
        subtitle: i18n("Keyboards and mice are always allowed. Other USB devices are allowed only if they are plugged in now, so plug them in first.")
        standardButtons: Kirigami.Dialog.NoButton
        customFooterActions: [
            Kirigami.Action {
                text: i18n("Cancel")
                icon.name: "dialog-cancel"
                onTriggered: confirmUsb.reject()
            },
            Kirigami.Action {
                text: i18n("Turn on")
                icon.name: "security-high"
                enabled: !view.busy
                onTriggered: confirmUsb.accept()
            }
        ]
        onAccepted: view.store.setUsb(true)
    }
}

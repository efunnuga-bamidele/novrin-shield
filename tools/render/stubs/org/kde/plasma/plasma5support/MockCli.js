// What /usr/bin/novrin-shield and /usr/bin/novrin-shield-net print, per mock state, for the commands
// main.qml runs: av-status and score/firewall/dns/usb status are key=value lines, quarantine list
// and usb blocked tab-separated lines (linux/bin/novrin-shield, linux/libexec/novrin-shield-net).
// States (the grabber's --state):
//   idle     never checked: score answers without a score= line, no scan has run
//   running  a check-up under way: firewall, USB and the antivirus have answered; score and dns
//            status are held back (null: still running), so the view shows them in progress
//   running-dns  the same, with dns status answered: only the score is held back
//   done     mixed: firewall and USB OK; DNS not encrypted, updates off and hardening missing need
//            attention; Secure Boot could not be checked (unknown); score 58
//   lists    as done, with a file in quarantine and a blocked USB device (the Settings lists)
// Changes (scan, realtime, firewall mode, …) answer exit 0 with nothing: nothing happens in a render.
.pragma library

function kv(o) { return Object.keys(o).map(k => k + "=" + o[k]).join("\n") + "\n"; }

const scoreDone = {
    firewall: "yes", firewall_mode: "home", dns_encrypted: "no", usbguard: "yes", hardening: "no",
    selinux_enforcing: "yes", secure_boot: "unknown", auto_updates: "no", score: "58"
};
const scoreIdle = {
    firewall: "yes", firewall_mode: "home", dns_encrypted: "no", usbguard: "no", hardening: "no",
    selinux_enforcing: "yes", secure_boot: "unknown", auto_updates: "no"
};
const avDone = {
    engine: "clamav", engine_version: "1.4.2", signatures_updated: "2026-12-14", signatures_age_days: "0",
    last_scan: "2026-12-14 09:12", last_scan_kind: "quick", last_scan_result: "clean", last_scan_infected: "0",
    quarantine_count: "0", realtime: "on", scheduled_scan: "on"
};
const avIdle = {
    engine: "clamav", engine_version: "1.4.2", signatures_updated: "", signatures_age_days: "",
    last_scan: "", last_scan_kind: "", last_scan_result: "none", last_scan_infected: "",
    quarantine_count: "0", realtime: "off", scheduled_scan: "off"
};
const firewall = { running: "yes", default_zone: "novrin-home", active_zones: "novrin-home", mode: "home", open_wifi: "on" };
const dns = { mode: "off", over_tls: "no", servers: "192.168.1.1" };

// argv of a source: its single-quoted words (the trailing " #N" makes each source unique).
function argv(source) {
    const out = [];
    const re = /'((?:[^']|'\\'')*)'/g;
    let m;
    while ((m = re.exec(source)) !== null) out.push(m[1].replace(/'\\''/g, "'"));
    return out;
}

function answer(state, source) {
    const a = argv(source);
    const ok = stdout => ({ "exit code": 0, "exit status": 0, stdout: stdout, stderr: "" });
    const idle = state === "idle";
    const cmd = a.slice(1).join(" ");
    if (a[0] === "novrin-shield") {
        if (cmd === "av-status") return ok(kv(idle ? avIdle : avDone));
        if (state === "lists" && cmd === "quarantine list")
            return ok("q1\t2026-12-12T09:30:00\tEicar-Test-Signature\t/home/demo/Downloads/invoice-2026.pdf.exe\n");
        return ok("");  // quarantine list (empty), scans, realtime, …
    }
    if (a[0] !== "novrin-shield-net") return ok("");  // pkexec changes, plasmawindowed
    if (state === "running" && (cmd === "score" || cmd === "dns status")) return null;
    if (state === "running-dns" && cmd === "score") return null;
    if (cmd === "score") return ok(kv(idle ? scoreIdle : scoreDone));
    if (cmd === "firewall status") return ok(kv(firewall));
    if (cmd === "dns status") return ok(kv(dns));
    if (cmd === "usb status") return ok(kv({ protection: idle ? "off" : "on", enabled: idle ? "no" : "yes", rules: idle ? "0" : "4" }));
    if (cmd === "usb blocked") return ok(state === "lists" ? "7\t1234:5678\tKingston DataTraveler\n" : "");
    return ok("");
}

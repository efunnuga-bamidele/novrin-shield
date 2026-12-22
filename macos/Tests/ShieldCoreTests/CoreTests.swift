import CryptoKit
import Foundation
import NovrinKit
import Testing
@testable import ShieldCore

final class Place {
    let url = URL(filePath: Disk.realPath(FileManager.default.temporaryDirectory.path)!).appending(path: "novrin-shield-test-\(UUID().uuidString)")
    init() { try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: url) }
    func file(_ name: String, _ text: String = "x") -> String {
        let u = url.appending(path: name)
        try! FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try! Data(text.utf8).write(to: u)
        return u.path
    }
    func folder(_ name: String) -> AppFolder { AppFolder(url: url.appending(path: name)) }
}
private func mode(_ path: String) -> Int { Disk.info(path).map { Int($0.st_mode & 0o777) } ?? -1 }
private func text(_ path: String) -> String? { try? String(contentsOfFile: path, encoding: .utf8) }

struct Reference: Decodable {
    struct Parse: Decodable { let text: String, want: [String: String] }
    struct Clam: Decodable { let text: String, threats: [ScanResult.Threat], errors: Int, scanned: Int? }
    let parse: [Parse], clam: [Clam], agent, https, tls, config: String
    static let old = try! JSONDecoder().decode(Reference.self, from: Data(contentsOf: Bundle.module.url(forResource: "Fixtures/reference", withExtension: "json")!))
}

@Suite struct ReferenceTests {
    /// Every check reads the same texts the way version 1.3 did.
    @Test func checksAsBefore() {
        #expect(Reference.old.parse.count > 20)
        for one in Reference.old.parse { for (id, want) in one.want { #expect(Facts.parse(Check.ID(rawValue: id)!, one.text).rawValue == want, "\(id): \(one.text)") } }
    }
    @Test func scannerAnswersAsBefore() {
        for one in Reference.old.clam {
            let now = ClamAV.parse(one.text)
            #expect(now.threats == one.threats && now.unread == one.errors && now.scanned == one.scanned, "\(one.text)")
        }
    }
    @Test func filesForMacOSAsBefore() throws {
        #expect(MacOS.weeklyScan(program: "/Applications/A&B <x>.app/Contents/MacOS/Novrin Shield") == Reference.old.agent)
        #expect(MacOS.dnsProfile(.https) == Reference.old.https && MacOS.dnsProfile(.tls) == Reference.old.tls)
        #expect(ClamAV.config("/d/clamav") == Reference.old.config)
        for file in [MacOS.weeklyScan(program: "/a"), MacOS.dnsProfile(.https), MacOS.dnsProfile(.tls)] { _ = try PropertyListSerialization.propertyList(from: Data(file.utf8), format: nil) }
    }
}

@Suite struct ScoreTests {
    @Test func weightsAndBands() {
        #expect(Check.all.map(\.weight).reduce(0, +) == 100 && Set(Check.all.map(\.id)) == Set(Check.ID.allCases))
        #expect([100, 80, 79, 50, 49, 0].map(Score.band) == [.good, .good, .fair, .fair, .attention, .attention])
        #expect(Area.all.flatMap(\.checks).sorted { $0.rawValue < $1.rawValue } == Check.ID.allCases.sorted { $0.rawValue < $1.rawValue })
    }
    @Test func whatIsHiddenKeepsItsPoints() {
        var all = Dictionary(uniqueKeysWithValues: Check.ID.allCases.map { ($0, Status.ok) })
        #expect(Score(all).value == 100)
        all[.filevault] = .attention; all[.stealth] = .attention; all[.dns] = .unknown
        let s = Score(all)
        #expect(s.value == 75 && s.grade == "Fair" && s.attentionLine == "2 need attention" && s.unknown == 1)
        #expect(Score([:]).value == nil && Score([:]).grade == "Not known")
        #expect(Area.all[0].result(all).line == "1 needs attention" && Area.all[2].result(all).status == .unknown && Area.all[4].result(all).line == "All on" && Area.all[3].result(all).line == "On")
    }
    @Test func readingAll() async {
        let found = await Facts.read(run: { $0.args == ["status"] && $0.program.contains("csrutil") ? Answer(code: 0, out: "status: enabled.") : $0.program.contains("fdesetup") ? Answer(code: 1, out: "FileVault is On") : Answer(code: 0, out: "nonsense") }, port: { $0 == 5900 })
        #expect(found[.sip] == .ok && found[.remote] == .attention && found[.firewall] == .unknown)
        #expect(found[.filevault] == .unknown, "a command that failed says nothing")
        #expect(found.count == 9 && Facts.remote(false, false) == .ok && Facts.remote(nil, false) == .unknown)
    }
    @Test func ports() throws {
        let s = socket(AF_INET, SOCK_STREAM, 0)
        var a = sockaddr_in(); a.sin_family = sa_family_t(AF_INET); a.sin_addr.s_addr = UInt32(0x7F00_0001).bigEndian
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        withUnsafeMutablePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { _ = bind(s, $0, size); listen(s, 1); getsockname(s, $0, &size) } }
        let port = UInt16(bigEndian: a.sin_port)
        #expect(Facts.isListening(port) == true)
        close(s)
        #expect(Facts.isListening(port) == false)
    }
    @Test func phases() {
        var phase = Phase.checking, seen: [Phase] = []
        while phase != .done { phase = phase.next; seen.append(phase) }
        #expect(seen == (0..<6).map(Phase.showing) + [.done] && Phase.checking.progress == 0.5 / 6 && Phase.done.progress == 1)
    }
    @Test func tilesNeverOverlap() {
        for active in 0..<6 {
            var used = Set<Int>()
            for c in TileLayout.cells(active: active) { for r in 0..<c.span { for k in 0..<c.span { #expect(used.insert((c.row + r) * 3 + c.column + k).inserted) } } }
            #expect(used == Set(0..<9))
        }
        let size = CGSize(width: 900, height: 700), wide = (900.0 - 48 - 32) / 3, high = (700.0 - 150 - 24 - 32) / 3
        #expect(TileLayout.tile(0, .checking, in: size) == CGRect(x: 24, y: 24, width: 2 * wide + 16, height: 2 * high + 16))
        #expect(abs(Double(TileLayout.tile(1, .checking, in: size).minX) - (24 + 2 * (wide + 16))) < 0.001)
        #expect(TileLayout.tile(4, .done, in: size).minX == 24 + wide + 16 && TileLayout.tile(0, .done, in: size).minY == 176)
        #expect(abs(TileLayout.tile(5, .done, in: size).maxY - 550) < 0.001)
    }
}

@Suite struct QuarantineTests {
    @Test func keepsPutsBackAndDeletes() throws {
        let place = Place(), q = Quarantine(folder: place.folder("quarantine")), f = place.file("Downloads/x.bin", "payload")
        chmod(f, 0o640)
        let id = try q.add(f, threat: "Some.Threat"), kept = q.folder.file("\(id).quarantined").path
        #expect(Disk.info(f) == nil && mode(q.folder.url.path) == 0o700 && mode(kept) == 0 && mode(q.folder.file("\(id).json").path) == 0o600)
        #expect(q.list().map(\.path) == [f] && q.list()[0].threat == "Some.Threat" && q.list()[0].when != nil)
        #expect(try q.restore(id) == f)
        #expect(text(f) == "payload" && mode(f) == 0o640 && q.list().isEmpty)
        let again = try q.add(f, threat: "T")
        _ = place.file("Downloads/x.bin", "new")
        #expect(throws: Refusal.self) { try q.restore(again) }
        #expect(text(f) == "new" && mode(q.folder.file("\(again).quarantined").path) == 0 && q.list().count == 1)
        try q.delete(again)
        #expect(try FileManager.default.contentsOfDirectory(atPath: q.folder.url.path).isEmpty)
        for bad in ["../../etc", "", again] { #expect(throws: Refusal.self) { try q.delete(bad) } }
    }
    @Test func aFailedMoveLeavesNothingBehind() throws {
        let place = Place(), q = Quarantine(folder: place.folder("q")), f = place.file("locked/a")
        chmod(place.url.appending(path: "locked").path, 0o500)
        defer { chmod(place.url.appending(path: "locked").path, 0o700) }
        #expect(throws: Refusal.self) { _ = try q.add(f, threat: "T") }
        #expect(text(f) == "x")
        #expect(try FileManager.default.contentsOfDirectory(atPath: q.folder.url.path).isEmpty)
    }
    @Test func linksAndDamagedRecords() throws {
        let place = Place(), q = Quarantine(folder: place.folder("q")), f = place.file("a")
        try FileManager.default.createSymbolicLink(atPath: place.url.path + "/link", withDestinationPath: f)
        #expect(throws: Refusal.self) { _ = try q.add(place.url.path + "/link", threat: "T") }
        let id = try q.add(f, threat: "T")
        _ = place.file("q/20200101000000-deadbeef.json", "{ not json")
        _ = place.file("q/20200101000001-deadbeef.json", #"{"id":"../../x","path":"/x","threat":"T","date":"d"}"#)
        #expect(q.list().map(\.id) == [id])
    }
    /// What version 1.3 wrote can still be put back.
    @Test func fromEarlier() throws {
        let place = Place(), q = Quarantine(folder: place.folder("q")), id = "20261221220057-0a1b2c3d", to = place.url.path + "/gone/bad.exe"
        chmod(place.file("q/\(id).quarantined", "old"), 0)
        _ = place.file("q/\(id).json", #"{"id":"\#(id)","path":"\#(to)","threat":"Evil","date":"2026-12-21T22:00:57.247Z","mode":420}"#)
        #expect(try q.restore(id) == to)
        #expect(text(to) == "old" && mode(to) == 0o644)
    }
    /// The file that appears at the last moment is kept, on the same disk and across disks.
    @Test func neverReplaces() throws {
        let place = Place(), from = place.file("from", "quarantined"), to = place.file("to", "precious")
        #expect(throws: Refusal.self) { try Disk.moveWithoutReplacing(from, to) }
        #expect(throws: Refusal.self) { try Disk.moveWithoutReplacing(from, to) { _, _ in errno = EXDEV; return -1 } }
        #expect(text(to) == "precious" && text(from) == "quarantined")
        unlink(to)
        try Disk.moveWithoutReplacing(from, to) { _, _ in errno = EXDEV; return -1 }
        #expect(text(to) == "quarantined" && Disk.info(from) == nil)
    }
}

@Suite struct ScanTests {
    private func scan(_ place: Place, _ targets: [String], allowed: AllowList? = nil, _ answer: Answer) async -> ScanResult {
        await Scan(kind: .quick, targets: targets, clamscan: "/bin/false", database: URL(filePath: "/d"), quarantine: Quarantine(folder: place.folder("q")), allowed: allowed ?? AllowList(folder: place.folder("s"))).run { _ in answer }.result
    }
    @Test func onlyRegularFilesInsideTheTargets() async throws {
        let place = Place(), inside = place.file("in/bad"), outside = place.file("out/other"), near = place.file("in-other/bad")
        try FileManager.default.createSymbolicLink(atPath: place.url.path + "/in/link", withDestinationPath: outside)
        let said = [inside, outside, near, place.url.path + "/in/link"].map { "\($0): Evil FOUND\n" }.joined() + "Scanned files: 4\n"
        let r = await scan(place, [place.url.path + "/in"], Answer(code: 1, out: said))
        #expect(r.result == .infected && r.infected == 1 && r.moved.map(\.path) == [inside] && r.moved[0].id != nil && r.notMoved.isEmpty && r.unclear == 3)
        #expect(text(outside) == "x" && text(near) == "x" && Disk.info(inside) == nil)
        #expect(Words.finished(r, stopped: false) == "Found 1 harmful file and moved it to quarantine. The scanner reported something harmful that could not be found again under its name. Scan again and look under Details.")
        var some = ScanResult(kind: .quick, result: .infected); some.infected = 4; some.moved = r.moved
        #expect(Words.finished(some, stopped: false) == "Found 4 harmful files and moved 1 to quarantine. 3 could not be moved.")
    }
    @Test func outcomes() async {
        let place = Place(); _ = place.file("in/a")
        let t = [place.url.path + "/in"]
        func outcome(_ code: Int32, _ out: String) async -> ScanResult.Outcome { await scan(place, t, Answer(code: code, out: out)).result }
        #expect(await outcome(0, "Scanned files: 2") == .clean)
        #expect(await outcome(2, "/b: Access denied ERROR\nScanned files: 2") == .incomplete)
        #expect(await outcome(2, "LibClamAV Error: no database") == .error)
        #expect(await outcome(143, "") == .error)
        #expect(await scan(place, ["/nowhere/at/all"], Answer(code: 2, out: "")).result == .clean)
        #expect(Words.finished(ScanResult(kind: .quick, result: .error), stopped: true) == "Scan stopped.")
    }
    @Test func whatWasPutBackIsLeftAloneUntilItChanges() async throws {
        let place = Place(), f = place.file("real/a.bin", "v1"), allowed = AllowList(folder: place.folder("s"))
        try FileManager.default.createSymbolicLink(atPath: place.url.path + "/Downloads", withDestinationPath: place.url.path + "/real")
        try allowed.add(place.url.path + "/Downloads/a.bin")
        #expect(mode(place.url.path + "/s/allowlist.json") == 0o600)
        let answer = Answer(code: 1, out: "\(f): Evil FOUND\nScanned files: 1\n"), targets = [place.url.path + "/Downloads"]
        let same = await scan(place, targets, allowed: allowed, answer)
        #expect(same.result == .clean && same.allowed.count == 1 && text(f) == "v1")
        _ = place.file("real/a.bin", "v2")
        #expect(await scan(place, targets, allowed: allowed, answer).moved.count == 1)
    }
    @Test func theCommand() {
        let line = ClamAV.scan("/c/clamscan", database: "/d", leavingOut: ["/A b/q.(1)"], targets: ["/x", "-y"])
        #expect(line.program == "/usr/bin/nice" && Array(line.args.prefix(5)) == ["-n", "19", "/usr/sbin/taskpolicy", "-b", "/c/clamscan"])
        #expect(line.args.contains("--database=/d") && line.args.contains(#"--exclude-dir=^/A b/q\.\(1\)(/|$)"#) && line.args.suffix(3) == ["--", "/x", "-y"])
    }
    /// A folder's name can hold a line break, and so point the scanner's words at another file.
    @Test(.enabled(if: ClamAV.tool("clamscan") != nil)) func aForgedPathMovesNothingElse() async throws {
        let place = Place(), marker = "novrin harmless marker", md5 = Insecure.MD5.hash(data: Data(marker.utf8)).map { String(format: "%02x", $0) }.joined()
        _ = place.file("db/t.hdb", "\(md5):\(marker.utf8.count):Novrin.Test\n")
        let innocent = place.file("home/Documents/tax.pdf", "my taxes"), harmful = place.file("home/a\n" + innocent, marker), plain = place.file("home/plain.bin", marker)
        let r = await Scan(kind: .full, targets: [place.url.path + "/home"], clamscan: ClamAV.tool("clamscan")!, database: place.url.appending(path: "db"), quarantine: Quarantine(folder: place.folder("q")), allowed: AllowList(folder: place.folder("s"))).run { await Command.run($0) }.result
        #expect(text(innocent) == "my taxes" && text(harmful) == marker && r.moved.map(\.path) == [plain] && r.notMoved.isEmpty && r.unclear == 1 && r.result == .infected)
    }
    @Test func aFileReplacedMeanwhileStays() async {
        let place = Place(), f = place.file("in/a.bin", "bad"), said = "\(f): Evil FOUND\nScanned files: 1\n"
        var runs = 0
        let r = await Scan(kind: .full, targets: [place.url.path + "/in"], clamscan: "/c", database: URL(filePath: "/d"), quarantine: Quarantine(folder: place.folder("q")), allowed: AllowList(folder: place.folder("s"))).run { _ in
            runs += 1
            if runs == 2 { _ = place.file("in/a.bin", "a good one") }
            return Answer(code: 1, out: said)
        }.result
        #expect(runs == 2 && r.moved.isEmpty && r.notMoved.count == 1 && text(f) == "a good one")
        #expect(Words.finished(r, stopped: true).hasPrefix("The scan was stopped before 1 harmful file could be moved."))
    }
    /// The real scanner, with one made-up definition for the harmless EICAR test text.
    @Test(.enabled(if: ClamAV.tool("clamscan") != nil)) func theRealScanner() async throws {
        let place = Place(), eicar = #"X5O!P%@AP[4\PZX54(P^)7CC)7}$"# + "EICAR-STANDARD-ANTIVIRUS-TEST-FILE!$H+H*"
        let md5 = Insecure.MD5.hash(data: Data(eicar.utf8)).map { String(format: "%02x", $0) }.joined()
        _ = place.file("home/Support (x)/db/novrin-test.hdb", "\(md5):\(eicar.utf8.count):Novrin.Test.EICAR\n")
        let bad = place.file("home/files/eicar.com", eicar), clean = place.file("home/files/clean.txt", "hello")
        let q = Quarantine(folder: place.folder("home/Support (x)/q"))
        let already = place.file("home/Support (x)/q/left.com", eicar)
        let (r, log) = await Scan(kind: .full, targets: [place.url.path + "/home"], clamscan: ClamAV.tool("clamscan")!, database: place.url.appending(path: "home/Support (x)/db"), quarantine: q, allowed: AllowList(folder: place.folder("s"))).run { await Command.run($0) }
        #expect(r.result == .infected && r.scanned == 2, "\(log)")
        #expect(r.moved.map(\.path) == [bad] && r.moved.first?.threat == "Novrin.Test.EICAR.UNOFFICIAL" && text(clean) == "hello" && text(already) == eicar, "the quarantine is not scanned again")
        #expect(q.list().count == 1)
    }
}

@Suite struct OtherTests {
    @Test func commands() async {
        #expect(await Command.run(Line("/bin/sh", ["-c", "echo out; echo err >&2; exit 3"])) == Answer(code: 3, out: "out\nerr\n"))
        #expect(await Command.run(Line("/nowhere", [])).code == 127)
        let began = Date()
        #expect(await Command.run(Line("/bin/sleep", ["20"]), seconds: 0.3).code == 143)
        let stopper = Stopper()
        async let long = Command.run(Line("/bin/sleep", ["20"]), stopper: stopper)
        try? await Task.sleep(for: .milliseconds(200)); stopper.stop()
        #expect(await long.code == 143)
        #expect(await Command.run(Line("/usr/bin/touch", ["/nowhere"]), stopper: stopper) == Answer(code: 143, out: ""), "stopped before it began")
        #expect(Date().timeIntervalSince(began) < 5)
    }
    @Test func firewallAndUpdates() throws {
        #expect(MacOS.set(.stealth, true).args[1].hasPrefix("do shell script \"/usr/libexec/ApplicationFirewall/socketfilterfw --setstealthmode on\" with administrator privileges"))
        #expect(MacOS.set(.firewall, false).args[1].contains("--setglobalstate off\""))
        #expect(MacOS.wasCancelled(Answer(code: 1, out: "execution error: User canceled. (-128)")) && !MacOS.wasCancelled(Answer(code: 1, out: "no")))
        #expect(MacOS.unload(uid: 501).args == ["bootout", "gui/501/org.novrin.shield.mac.weekly-scan"] && MacOS.load(URL(filePath: "/p.plist"), uid: 501).args == ["bootstrap", "gui/501", "/p.plist"])
        let place = Place(), db = place.folder("clamav")
        #expect(!ClamAV.hasDefinitions(db.url))
        #expect(try ClamAV.update("/f", database: db).args == ["--config-file=\(db.url.path)/freshclam.conf", "--datadir=\(db.url.path)", "--stdout"])
        _ = place.file("clamav/daily.cld")
        #expect(ClamAV.hasDefinitions(db.url) && ClamAV.definitionsDate(db.url) != nil && ClamAV.tool("daily.cld", in: [db.url.path]) == nil)
    }
    @Test func settingsFromEarlier() throws {
        let place = Place(), folder = place.folder("s")
        #expect(Settings.load(folder) == Settings())
        _ = place.file("s/settings.json", #"{"watchDownloads":true,"dnsProtocol":"TLS","lastScan":{"time":"2026-12-21T22:00:57.247Z","kind":"quick","result":"clean","scanned":5,"infected":0,"moved":[],"notMoved":[],"allowed":[],"errors":0}}"#)
        var s = Settings.load(folder)
        #expect(s.watchDownloads && s.dnsProtocol == .tls && s.lastScan?.scanned == 5 && s.lastScan?.when != nil && Words.last(s.lastScan).hasSuffix("nothing harmful found"))
        _ = place.file("s/failed.json", #"{"time":"2026-12-21T22:00:57.247Z","kind":"quick","result":"error"}"#)
        #expect(try JSONDecoder().decode(ScanResult.self, from: Data(contentsOf: folder.file("failed.json"))).result == .error)
        s.watchDownloads = false
        try s.save(folder)
        #expect(Settings.load(folder) == s)
        _ = place.file("s/settings.json", #"{"watchDownloads":"yes","dnsProtocol":"evil","lastScan":3}"#)
        #expect(Settings.load(folder) == Settings())
    }
    @Test @MainActor func downloads() async throws {
        #expect(["x.crdownload", ".DS_Store", "a.download", "A.PART", ""].allSatisfy(FolderWatch.isIgnored) && !FolderWatch.isIgnored("a.pdf"))
        let place = Place(); _ = place.file("d/old.txt")
        try await Task.sleep(for: .seconds(1))
        var seen: [String] = []
        let watch = try #require(FolderWatch(place.url.path + "/d", settle: .milliseconds(300)) { seen.append(($0 as NSString).lastPathComponent) })
        watch.know(place.file("d/restored.txt"))
        _ = place.file("d/big.zip.crdownload"); _ = place.file("d/inner/deep.txt")
        let f = place.file("d/file.pdf")
        try await Task.sleep(for: .milliseconds(150))
        _ = place.file("d/file.pdf", "longer")
        for _ in 0..<40 where seen.isEmpty { try await Task.sleep(for: .milliseconds(100)) }
        chmod(f, 0o600) // looked at again, but nothing in it changed
        try await Task.sleep(for: .seconds(2))
        #expect(seen == ["file.pdf"])
        _ = place.file("d/file.pdf", "changed again")
        rename(place.url.path + "/d/big.zip.crdownload", place.url.path + "/d/big.zip")
        for _ in 0..<40 where seen.count < 3 { try await Task.sleep(for: .milliseconds(100)) }
        #expect(seen.sorted() == ["big.zip", "file.pdf", "file.pdf"])
        watch.stop()
        _ = place.file("d/after.txt")
        try await Task.sleep(for: .seconds(1))
        #expect(seen.count == 3)
    }
}

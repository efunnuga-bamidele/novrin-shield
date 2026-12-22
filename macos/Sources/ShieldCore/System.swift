import Foundation

/// What is written for macOS itself: the weekly scan, the encrypted DNS profile and the firewall commands.
public enum MacOS {
    public static let label = "org.novrin.shield.mac.weekly-scan"
    public static let scheduled = "--scheduled-scan"
    public static var agentName: String { "\(label).plist" }

    static func escape(_ s: String) -> String { s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;") }
    private static func plist(_ body: String) -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        \(body)
        </plist>

        """
    }

    /// Starts the app for a quick scan on Mondays at noon. macOS runs one it slept through when the Mac wakes.
    public static func weeklyScan(program: String) -> String {
        plist("""
        <dict>
          <key>Label</key><string>\(label)</string>
          <key>ProgramArguments</key>
          <array>
            <string>\(escape(program))</string>
            <string>\(scheduled)</string>
          </array>
          <key>StartCalendarInterval</key>
          <dict><key>Weekday</key><integer>1</integer><key>Hour</key><integer>12</integer><key>Minute</key><integer>0</integer></dict>
          <key>ProcessType</key><string>Background</string>
          <key>LowPriorityIO</key><true/>
          <key>Nice</key><integer>19</integer>
        </dict>
        """)
    }
    public static func load(_ agent: URL, uid: uid_t) -> Line { Line("/bin/launchctl", ["bootstrap", "gui/\(uid)", agent.path]) }
    public static func unload(uid: uid_t) -> Line { Line("/bin/launchctl", ["bootout", "gui/\(uid)/\(label)"]) }

    public enum DNSProtocol: String, Codable, CaseIterable, Sendable { case https = "HTTPS", tls = "TLS" }
    public static let profileName = "Novrin Shield encrypted DNS.mobileconfig"
    /// Quad9, encrypted. macOS then uses it for every lookup, with nothing in the clear to fall back on.
    public static func dnsProfile(_ kind: DNSProtocol) -> String {
        let server = switch kind {
        case .https: "<key>ServerURL</key><string>https://dns.quad9.net/dns-query</string>"
        case .tls: "<key>ServerName</key><string>dns.quad9.net</string>"
        }
        return plist("""
        <dict>
          <key>PayloadContent</key>
          <array>
            <dict>
              <key>DNSSettings</key>
              <dict>
                <key>DNSProtocol</key><string>\(kind.rawValue)</string>
                <key>ServerAddresses</key>
                <array>
                  <string>9.9.9.9</string>
                  <string>149.112.112.112</string>
                  <string>2620:fe::fe</string>
                  <string>2620:fe::9</string>
                </array>
                \(server)
              </dict>
              <key>PayloadDisplayName</key><string>Quad9 encrypted DNS</string>
              <key>PayloadIdentifier</key><string>org.novrin.shield.dns.settings</string>
              <key>PayloadType</key><string>com.apple.dnsSettings.managed</string>
              <key>PayloadUUID</key><string>A1B2C3D4-E5F6-4A7B-8C9D-0E1F2A3B4C5D</string>
              <key>PayloadVersion</key><integer>1</integer>
            </dict>
          </array>
          <key>PayloadDescription</key><string>Sends your Mac's DNS lookups to Quad9 (dns.quad9.net), encrypted. Made by Novrin Shield.</string>
          <key>PayloadDisplayName</key><string>Novrin Shield: encrypted DNS</string>
          <key>PayloadIdentifier</key><string>org.novrin.shield.dns</string>
          <key>PayloadRemovalDisallowed</key><false/>
          <key>PayloadType</key><string>Configuration</string>
          <key>PayloadUUID</key><string>6E1B2F3A-0C4D-4E5F-8A9B-1C2D3E4F5A6B</string>
          <key>PayloadVersion</key><integer>1</integer>
        </dict>
        """)
    }

    public enum FirewallSwitch: String, Sendable, CaseIterable {
        case firewall, stealth
        public var name: String { self == .firewall ? "The firewall" : "Stealth mode" }
    }
    /// One of four fixed commands, behind macOS's own password prompt.
    public static func set(_ part: FirewallSwitch, _ on: Bool) -> Line {
        let command = "\(Facts.firewall) \(part == .firewall ? "--setglobalstate" : "--setstealthmode") \(on ? "on" : "off")"
        return Line("/usr/bin/osascript", ["-e", "do shell script \"\(command)\" with administrator privileges with prompt \"Novrin Shield needs your password to change the firewall.\""])
    }
    public static func wasCancelled(_ answer: Answer) -> Bool { answer.out.contains("-128") || answer.out.range(of: "cancel", options: .caseInsensitive) != nil }
}

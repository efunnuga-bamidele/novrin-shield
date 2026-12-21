// Novrin Shield for Mac: what is written for macOS itself. The weekly scan's LaunchAgent, the
// encrypted DNS configuration profile, and the admin command that turns the firewall on or off.
'use strict';

const LABEL = 'org.novrin.shield.mac.weekly-scan';
const xml = s => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
const plist = body => `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
${body}
</plist>
`;

// A weekly quick scan: the app started with --scheduled-scan, Mondays at 12:00 (launchd runs a
// missed one when the Mac wakes).
function launchAgentPlist(program, { weekday = 1, hour = 12 } = {}) {
  const args = (Array.isArray(program) ? program : [program]).concat('--scheduled-scan');
  return plist(`<dict>
  <key>Label</key><string>${LABEL}</string>
  <key>ProgramArguments</key>
  <array>
${args.map(a => `    <string>${xml(a)}</string>`).join('\n')}
  </array>
  <key>StartCalendarInterval</key>
  <dict><key>Weekday</key><integer>${weekday}</integer><key>Hour</key><integer>${hour}</integer><key>Minute</key><integer>0</integer></dict>
  <key>ProcessType</key><string>Background</string>
  <key>LowPriorityIO</key><true/>
  <key>Nice</key><integer>19</integer>
</dict>`);
}

// Quad9 over HTTPS (DoH) or TLS (DoT): a DNSSettings payload. macOS uses it for every lookup;
// there is no opportunistic fallback, so a captive portal may need the profile removed for a while.
const DNS_PROFILE_ID = 'org.novrin.shield.dns';
const QUAD9 = ['9.9.9.9', '149.112.112.112', '2620:fe::fe', '2620:fe::9'];
function dnsProfile({ protocol = 'HTTPS', uuid = '6E1B2F3A-0C4D-4E5F-8A9B-1C2D3E4F5A6B', payloadUuid = 'A1B2C3D4-E5F6-4A7B-8C9D-0E1F2A3B4C5D' } = {}) {
  if (protocol !== 'HTTPS' && protocol !== 'TLS') throw new Error(`unknown DNS protocol ${protocol}`);
  const server = protocol === 'HTTPS'
    ? '<key>ServerURL</key><string>https://dns.quad9.net/dns-query</string>'
    : '<key>ServerName</key><string>dns.quad9.net</string>';
  return plist(`<dict>
  <key>PayloadContent</key>
  <array>
    <dict>
      <key>DNSSettings</key>
      <dict>
        <key>DNSProtocol</key><string>${protocol}</string>
        <key>ServerAddresses</key>
        <array>
${QUAD9.map(a => `          <string>${a}</string>`).join('\n')}
        </array>
        ${server}
      </dict>
      <key>PayloadDisplayName</key><string>Quad9 encrypted DNS</string>
      <key>PayloadIdentifier</key><string>${DNS_PROFILE_ID}.settings</string>
      <key>PayloadType</key><string>com.apple.dnsSettings.managed</string>
      <key>PayloadUUID</key><string>${payloadUuid}</string>
      <key>PayloadVersion</key><integer>1</integer>
    </dict>
  </array>
  <key>PayloadDescription</key><string>Sends your Mac's DNS lookups to Quad9 (dns.quad9.net), encrypted. Made by Novrin Shield.</string>
  <key>PayloadDisplayName</key><string>Novrin Shield: encrypted DNS</string>
  <key>PayloadIdentifier</key><string>${DNS_PROFILE_ID}</string>
  <key>PayloadRemovalDisallowed</key><false/>
  <key>PayloadType</key><string>Configuration</string>
  <key>PayloadUUID</key><string>${uuid}</string>
  <key>PayloadVersion</key><integer>1</integer>
</dict>`);
}

// The firewall: only these fixed commands exist; nothing the person types reaches the shell.
const SOCKETFILTERFW = '/usr/libexec/ApplicationFirewall/socketfilterfw';
const FW_FLAGS = { firewall: '--setglobalstate', stealth: '--setstealthmode' };
function firewallCommand(setting, on) {
  const flag = FW_FLAGS[setting];
  if (!Object.hasOwn(FW_FLAGS, setting) || typeof on !== 'boolean') throw new Error('invalid firewall setting');
  const shell = `${SOCKETFILTERFW} ${flag} ${on ? 'on' : 'off'}`;
  // osascript asks for an administrator's password in macOS's own dialog.
  return { file: '/usr/bin/osascript', args: ['-e', `do shell script "${shell}" with administrator privileges`] };
}

module.exports = { LABEL, launchAgentPlist, DNS_PROFILE_ID, dnsProfile, firewallCommand };

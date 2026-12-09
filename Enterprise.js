// NetworkManager scripts for enterprise (802.1X) Wi-Fi, and their output.
//
// Reads are typed: every profile setting is fetched on its own with
// `nmcli -e no -g FIELD connection show uuid UUID`, so the whole output is
// that one value, verbatim (an SSID may hold colons, tabs or newlines), and
// nothing is split. The list of profiles is `nmcli -t -e yes -f TYPE,UUID`,
// whose two fields hold neither ":" nor "\"; a line in any other shape fails
// the read instead of being skipped. Profiles are only ever named by UUID.
// LC_ALL=C keeps nmcli's words (yes/no) unlocalized.
//   load UUID [SSID]  reads a profile's settings into $p (stops after the
//                     SSID when it is not SSID); get NAME prints one of them
//   eap         the profile logs in over 802.1X (WPA/WPA3-Enterprise, dynamic WEP, LEAP)
//   ca, domain  it names a CA to chain to; a domain the server must match
//   verified    both: it authenticates the server
//   legacy      a profile exactly as the earlier enterprise setup saved it
//               (this plugin before 1.0.2, and Omarchy's own network panel):
//               PEAP/MSCHAPv2, auth-timeout 8, named after its SSID, no CA, no domain
//   wifi        every saved Wi-Fi profile, by UUID
//   esc         a value on one line: "\" "\n" "\t" stand for themselves (see unescape)
var nmFunctions =
  "export LC_ALL=C; set -o pipefail; declare -A p;" +
  " f() { nmcli -e no -g \"$1\" connection show uuid \"$2\"; };" +
  " get() { printf '%s' \"${p[$1]}\"; };" +
  " load() { local k; p=(); p[802-11-wireless.ssid]=$(f 802-11-wireless.ssid \"$1\") || return 1;" +
  " [ -z \"$2\" ] || [ \"$(get 802-11-wireless.ssid)\" = \"$2\" ] || return 0;" +
  " p[802-11-wireless-security.key-mgmt]=$(f 802-11-wireless-security.key-mgmt \"$1\") || return 1; eap || return 0;" +
  " for k in connection.id connection.autoconnect 802-1x.eap 802-1x.phase2-auth 802-1x.auth-timeout" +
  " 802-1x.system-ca-certs 802-1x.ca-cert 802-1x.domain-suffix-match 802-1x.domain-match;" +
  " do p[$k]=$(f \"$k\" \"$1\") || return 1; done; };" +
  " eap() { case \"$(get 802-11-wireless-security.key-mgmt)\" in wpa-eap|wpa-eap-suite-b-192|ieee8021x) ;; *) return 1;; esac; };" +
  " ca() { [ \"$(get 802-1x.system-ca-certs)\" = yes ] || [ -n \"$(get 802-1x.ca-cert)\" ]; };" +
  " domain() { [ -n \"$(get 802-1x.domain-suffix-match)\" ] || [ -n \"$(get 802-1x.domain-match)\" ]; };" +
  " verified() { ca && domain; };" +
  " legacy() { eap && ! ca && ! domain && [ \"$(get 802-1x.eap)\" = peap ] && [ \"$(get 802-1x.phase2-auth)\" = mschapv2 ]" +
  " && [ \"$(get 802-1x.auth-timeout)\" = 8 ] && [ \"$(get connection.id)\" = \"$(get 802-11-wireless.ssid)\" ]; };" +
  " wifi() { nmcli -t -e yes -f TYPE,UUID connection show" +
  " | awk -F: '!/^[^:\\\\]+:[0-9A-Fa-f-]+$/ { bad = 1; next } $1 == \"802-11-wireless\" { print $2 } END { exit bad }'; };" +
  " esc() { local v=${1//\\\\/\\\\\\\\}; v=${v//$'\\n'/\\\\n}; v=${v//$'\\t'/\\\\t}; printf '%s' \"$v\"; };"

// Run before the panel reconnects a saved network ($1), whatever security the
// access point advertises. Exits 0 when none of the SSID's saved profiles
// would log in over 802.1X without authenticating the server, 1 when some
// would (reconnecting one hands the MSCHAPv2 exchange to any access point that
// answers for the SSID) and prints their UUIDs, one per line, 2 when the
// profiles could not be read. Anything but 0 means the panel does not connect.
var enterpriseProfileCheckScript = nmFunctions +
  " list=$(wifi) || exit 2; found=;" +
  " for u in $list; do load \"$u\" \"$1\" || exit 2; [ \"$(get 802-11-wireless.ssid)\" = \"$1\" ] || continue;" +
  " eap && ! verified && found=\"$found$u\"$'\\n'; done;" +
  " [ -z \"$found\" ] && exit 0; printf '%s' \"$found\"; exit 1"

// The UUID the check printed, when it found exactly one profile to replace;
// "" otherwise, so nothing is replaced on a guess.
function singleUnverifiedProfile(text) {
  var uuids = String(text || "").split("\n").filter(function(line) {
    return /^[0-9A-Fa-f-]+$/.test(line)
  })
  return uuids.length === 1 ? uuids[0] : ""
}

// Run when the plugin loads and whenever the panel opens, before anyone asks
// to connect. NetworkManager auto-connects saved profiles on its own, so a
// legacy profile (see nmFunctions) would hand its MSCHAPv2 exchange to an
// impersonating server without the panel ever being involved. Each one still
// auto-connecting gets `connection.autoconnect no` and, if it is up right
// now, is brought down; nothing else in it changes, its password included.
// Reconnecting it from the panel then asks for the server and replaces it.
// A profile already set not to auto-connect is left alone: if it is up, the
// user started it on purpose. Prints one line per legacy profile, the SSID
// escaped (esc):
//   paused<TAB>SSID     paused just now
//   down<TAB>SSID       paused just now, and the live connection brought down
//   kept<TAB>SSID       already not auto-connecting
//   failed<TAB>SSID     could not be changed (still auto-connects)
// Every bar (one per screen) runs it, so runs take turns on a lock on the
// runtime directory (no file of its own): the later ones find the profiles
// already paused and report them as kept.
var legacyEnterpriseGuardScript = nmFunctions +
  " exec 9<\"${XDG_RUNTIME_DIR:-/tmp}\" && flock -w 30 9 || exit 2;" +
  " list=$(wifi) || exit 2; active=$(nmcli -g UUID connection show --active) || exit 2;" +
  " for u in $list; do load \"$u\" && legacy || continue; ssid=$(esc \"$(get 802-11-wireless.ssid)\");" +
  " if [ \"$(get connection.autoconnect)\" = no ]; then printf 'kept\\t%s\\n' \"$ssid\"; continue; fi;" +
  " if ! nmcli connection modify uuid \"$u\" connection.autoconnect no >/dev/null; then printf 'failed\\t%s\\n' \"$ssid\"; continue; fi;" +
  " if printf '%s\\n' \"$active\" | grep -qxF \"$u\"; then nmcli connection down uuid \"$u\" >/dev/null; printf 'down\\t%s\\n' \"$ssid\";" +
  " else printf 'paused\\t%s\\n' \"$ssid\"; fi; done; exit 0"

// Undoes esc: "\\" "\n" "\t" back to a backslash, newline and tab.
function unescape(value) {
  return String(value).replace(/\\(.)/g, function(m, c) {
    return c === "n" ? "\n" : c === "t" ? "\t" : c
  })
}

// The guard's output as { paused: [SSIDs not auto-connecting until
// replaced], fresh: [paused by this run], down: [brought down by this run],
// failed: [could not be paused] }.
function parseGuardOutput(text) {
  var result = { paused: [], fresh: [], down: [], failed: [] }
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var tab = lines[i].indexOf("\t")
    if (tab < 0) continue
    var kind = lines[i].slice(0, tab)
    var ssid = unescape(lines[i].slice(tab + 1))
    if (kind === "failed") { result.failed.push(ssid); continue }
    if (kind !== "paused" && kind !== "down" && kind !== "kept") continue
    if (result.paused.indexOf(ssid) < 0) result.paused.push(ssid)
    if (kind === "paused" || kind === "down") result.fresh.push(ssid)
    if (kind === "down") result.down.push(ssid)
  }
  return result
}

// The password arrives on stdin and reaches nmcli through the scriptable
// `connection edit` editor -- argv is world-readable in /proc, so the secret
// must never be an argument (printf is a bash builtin, so no process spawns
// with it either).
//
// The server is always authenticated: its certificate must chain to a system
// CA and name the domain the user gave ($3). Without that, NetworkManager hands
// the MSCHAPv2 exchange to any access point that answers for the SSID. If it
// does not connect, the new profile goes and every other one stays as it was.
// Once it connects, at most one other profile goes: the one the user was
// reconnecting ($4, a UUID from the check), and only if it is still an 802.1X
// profile of this SSID that does not authenticate the server. Every other
// saved profile stays, whatever its SSID or security.
var enterpriseConnectScript = nmFunctions +
  " [ -n \"$3\" ] || exit 1; u=$(uuidgen); IFS= read -r pw;" +
  " { nmcli connection add type wifi con-name \"$1\" ssid \"$1\" connection.uuid \"$u\"" +
  " wifi-sec.key-mgmt wpa-eap 802-1x.eap peap 802-1x.phase2-auth mschapv2" +
  " 802-1x.system-ca-certs yes 802-1x.domain-suffix-match \"$3\"" +
  " 802-1x.identity \"$2\" 802-1x.auth-timeout 8 >/dev/null" +
  " && printf 'set 802-1x.password %s\\nsave\\nquit\\n' \"$pw\" | nmcli connection edit uuid \"$u\" >/dev/null" +
  " && nmcli connection up uuid \"$u\"; } || { nmcli connection delete uuid \"$u\" >/dev/null 2>&1; exit 1; };" +
  " [ -n \"$4\" ] && [ \"$4\" != \"$u\" ] && load \"$4\" \"$1\" || exit 0;" +
  " [ \"$(get 802-11-wireless.ssid)\" = \"$1\" ] && eap && ! verified" +
  " && nmcli connection delete uuid \"$4\" >/dev/null 2>&1; exit 0"

// The authentication server's domain, guessed from the identity
// ("ana@corp.example" -> "corp.example") so the field starts filled in.
function serverDomainFor(identity) {
  var at = String(identity || "").lastIndexOf("@")
  return at >= 0 ? String(identity).slice(at + 1).trim() : ""
}

if (typeof module !== "undefined") {
  module.exports = {
    enterpriseProfileCheckScript: enterpriseProfileCheckScript,
    singleUnverifiedProfile: singleUnverifiedProfile,
    legacyEnterpriseGuardScript: legacyEnterpriseGuardScript,
    parseGuardOutput: parseGuardOutput,
    enterpriseConnectScript: enterpriseConnectScript,
    serverDomainFor: serverDomainFor
  }
}

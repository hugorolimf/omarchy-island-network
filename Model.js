.import "Strings.js" as Strings

// Shared wording and the Wi-Fi list order of the panel. Pure JS, Node-testable.

function wifiIconFor(strength) {
  var icons = ["󰤯", "󰤟", "󰤢", "󰤥", "󰤨"]
  var index = Math.max(0, Math.min(4, Math.ceil(strength / 20) - 1))
  return icons[index]
}

function connectionIcon(kind, signalStrength) {
  if (kind === "wifi") return wifiIconFor(signalStrength)
  if (kind === "ethernet") return "󰈀"
  return "󰤮"
}

// Decimal comma in Portuguese, point in English.
function decimal(text) {
  return Strings.english ? String(text) : String(text).replace(".", ",")
}

function formatHeaderSpeed(mbps) {
  var v = parseInt(mbps, 10)
  if (!v || v < 0) return ""
  if (v >= 1000) return decimal((v / 1000).toFixed(v % 1000 === 0 ? 0 : 1)) + " Gbit/s"
  return v + " Mbit/s"
}

// Wi-Fi band state belongs in the selector section, not beside the hero name.
// Ethernet has no equivalent selector, so keep its negotiated link speed here.
function headerDetail(info) {
  var value = info || {}
  if (value.type === "ethernet") return formatHeaderSpeed(value.speed || "")
  return ""
}

function bandLabel(band) {
  if (band === "auto") return Strings.T("Automático")
  if (!band) return ""
  return decimal(band) + " GHz"
}

// Under Automatic the pills are hidden, so the header carries the live band
// instead -- "FAIXA DO WI-FI: 2,4 GHZ". Once a band is pinned the pills are on
// screen and say it themselves, so the header drops back to a plain label.
function bandSectionTitle(selected, current) {
  if (selected !== "auto") return Strings.T("FAIXA DO WI-FI")

  var label = bandLabel(current)
  if (label === "") return Strings.T("FAIXA DO WI-FI")

  return Strings.T("FAIXA DO WI-FI: ") + label.toUpperCase()
}

function bandTooltip(band) {
  if (band === "auto") return Strings.T("Deixar o Wi-Fi escolher a faixa")
  if (!band) return ""
  return Strings.T("Ficar em ") + bandLabel(band)
}

function decodeIwSsid(value) {
  var raw = String(value || "")

  try {
    var encoded = ""

    for (var i = 0; i < raw.length; i++) {
      if (raw[i] === "\\" && raw[i + 1] === "x" && /^[0-9a-f]{2}$/i.test(raw.substring(i + 2, i + 4))) {
        var hex = raw.substring(i + 2, i + 4)
        var byte = parseInt(hex, 16)
        encoded += byte < 32 || byte === 127 ? encodeURIComponent(raw.substring(i, i + 4)) : "%" + hex
        i += 3
      } else {
        encoded += encodeURIComponent(raw[i])
      }
    }

    return decodeURIComponent(encoded)
  } catch (error) {
    return raw
  }
}

function wifiRow(network) {
  if (!network) return null
  // Primitives only: rows become list-model data, so a WifiNetwork here puts a
  // live QObject wrapper in every delegate's var property. NetworkManager churn
  // (scans, AP removals) can destroy the object while a delegate is still
  // incubating, which segfaults quickshell in wrap_slowPath on the dangling
  // wrapper. Callers that need the object resolve it via networkForSsid().
  var connected = !!network.connected
  var known = !!network.known
  return {
    ssid: network.name || "",
    connected: connected,
    known: known,
    // Section of the list: saved networks (and the connected one) first.
    group: connected || known ? "known" : "other",
    strength: Math.round((network.signalStrength || 0) * 100),
    security: network.security
  }
}

// The list order: connected, then known, then the others, strongest first.
// Signal moves on every scan, so a row is ranked by the strength it had when
// it last moved by `threshold` points or more, and ties keep the order the
// rows already had: rows only change places on a real change.
//   rows      fresh rows (wifiRow), any order; a repeated SSID keeps the first
//   previous  the rows as shown now
//   rank      { ssid: ranking signal } from the last call
// Returns { rows, rank }.
function orderRows(rows, previous, rank, threshold) {
  var before = {}
  var oldRank = rank || {}
  var nextRank = {}
  var list = []
  var i
  for (i = 0; i < (previous || []).length; i++) before[previous[i].ssid] = i
  for (i = 0; i < (rows || []).length; i++) {
    var row = rows[i]
    if (!row || nextRank[row.ssid] !== undefined) continue
    var old = oldRank[row.ssid]
    nextRank[row.ssid] = old === undefined || Math.abs(row.strength - old) >= threshold ? row.strength : old
    list.push(row)
  }
  list.sort(function(a, b) {
    if (a.connected !== b.connected) return a.connected ? -1 : 1
    if (a.known !== b.known) return a.known ? -1 : 1
    var d = nextRank[b.ssid] - nextRank[a.ssid]
    if (d !== 0) return d
    var pa = before[a.ssid], pb = before[b.ssid]
    if (pa !== undefined && pb !== undefined) return pa - pb
    if (pa !== undefined || pb !== undefined) return pa !== undefined ? -1 : 1
    return a.ssid < b.ssid ? -1 : a.ssid > b.ssid ? 1 : 0
  })
  return { rows: list, rank: nextRank }
}

function wifiSectionTitle(wifiNetworks, index) {
  var networks = Array.isArray(wifiNetworks) ? wifiNetworks : []
  var net = networks[index]
  if (!net) return ""
  if (index > 0 && networks[index - 1] && networks[index - 1].group === net.group) return ""
  return net.group === "known" ? Strings.T("REDES CONHECIDAS") : Strings.T("OUTRAS REDES")
}

// OWE (Enhanced Open) encrypts traffic without authenticating the user, so it
// has no credentials to collect. The panel's lock is a credentials-required
// affordance, so OWE should neither show it nor open its attached prompt.
function requiresCredentials(security, openSecurity, oweSecurity) {
  // Only explicit passwordless types bypass the prompt. Unknown security
  // stays credentialed as the conservative fallback.
  return security !== openSecurity && security !== oweSecurity
}

function canForgetNetwork(network) {
  return !!(network && network.known && !network.connected)
}


function networkFailureReason(reason, needsCredentials, reasons) {
  var r = reasons || {}
  if (needsCredentials && reason === r.NoSecrets) return Strings.T("Senha necessária")
  if (needsCredentials && reason === r.WifiAuthTimeout) return Strings.T("Senha incorreta")
  if (reason === r.WifiNetworkLost) return Strings.T("Rede perdida")
  if (reason === r.WifiClientDisconnected) return Strings.T("Desconectado")
  if (reason === r.WifiClientFailed) return Strings.T("Falha na conexão")
  return Strings.T("Não foi possível conectar")
}

// Whether a failed connect should reopen the passphrase prompt. NoSecrets
// means credentials are missing only for a network that actually uses them.
// An auth timeout on such a network means the saved passphrase is wrong (the
// same profile a first failed attempt leaves behind as "known"), so the user
// needs a chance to re-enter it -- connectWithPsk overwrites the stored PSK on
// submit.
function shouldRepromptPassphrase(reason, needsCredentials, reasons) {
  var r = reasons || {}
  if (!needsCredentials) return false
  return reason === r.NoSecrets || reason === r.WifiAuthTimeout
}

if (typeof module !== "undefined") {
  module.exports = {
    decimal: decimal,
    wifiIconFor: wifiIconFor,
    connectionIcon: connectionIcon,
    formatHeaderSpeed: formatHeaderSpeed,
    headerDetail: headerDetail,
    bandLabel: bandLabel,
    bandSectionTitle: bandSectionTitle,
    bandTooltip: bandTooltip,
    decodeIwSsid: decodeIwSsid,
    wifiRow: wifiRow,
    orderRows: orderRows,
    wifiSectionTitle: wifiSectionTitle,
    requiresCredentials: requiresCredentials,
    canForgetNetwork: canForgetNetwork,
    networkFailureReason: networkFailureReason,
    shouldRepromptPassphrase: shouldRepromptPassphrase
  }
}

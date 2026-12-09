.import "Strings.js" as Strings
.import "Model.js" as Model

// The Wi-Fi card as the kernel and NetworkManager report it: parses the one
// read scripts/status.sh makes per refresh, and words it for the panel.
// Pure JS (no QML types), so it stays Node-testable.

function bandForFreq(mhz) {
  if (mhz >= 2400 && mhz < 2500) return "2.4"
  if (mhz >= 4900 && mhz < 5925) return "5"
  if (mhz >= 5925 && mhz < 7125) return "6"
  return ""
}

function channelForFreq(mhz) {
  if (mhz === 2484) return 14
  if (mhz >= 2400 && mhz < 2500) return Math.round((mhz - 2407) / 5)
  if (mhz >= 4900 && mhz < 5925) return Math.round((mhz - 5000) / 5)
  if (mhz >= 5925 && mhz < 7125) return Math.round((mhz - 5950) / 5)
  return 0
}

// NetworkManager's 802-11-wireless.band value as the panel's band key.
function bandFromNm(value) {
  if (value === "bg") return "2.4"
  if (value === "a") return "5"
  if (value === "6GHz") return "6"
  return "auto"
}

// nmcli's terse mode escapes ':' and '\' inside values; split on the bare
// colons only, so an SSID holding a colon is reassembled verbatim.
function splitTerse(line) {
  var safe = line.replace(/\\\\/g, "\u0002").replace(/\\:/g, "\u0001")
  return safe.split(":").map(function(field) {
    return field.replace(/\u0001/g, ":").replace(/\u0002/g, "\\")
  })
}

// status.sh output: `key<TAB>value` lines, then raw blocks after `@name`
// lines (`@kv` goes back to key/value lines).
function parseStatus(raw) {
  var out = { kv: {}, blocks: {} }
  var lines = String(raw || "").split("\n")
  var section = "kv"
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i]
    if (line.charAt(0) === "@") {
      section = line.slice(1)
      if (section !== "kv" && out.blocks[section] === undefined) out.blocks[section] = ""
      continue
    }
    if (section !== "kv") { out.blocks[section] += line + "\n"; continue }
    var tab = line.indexOf("\t")
    if (tab > 0) out.kv[line.slice(0, tab)] = line.slice(tab + 1).trim()
  }
  return out
}

// One bitrate line of `iw link`: "866.7 MBit/s VHT-MCS 9 80MHz short GI VHT-NSS 2".
// gen: 7 (EHT), 6 (HE), 5 (VHT), 4 (HT), 0 (legacy rates).
function parseRate(text) {
  var s = String(text || "")
  var m = s.match(/^\s*([\d.]+)\s*MBit\/s/)
  if (!m) return null
  var rate = { mbps: parseFloat(m[1]), gen: 0, mcs: -1, nss: 0, width: 0 }
  var kinds = [["EHT", 7], ["HE", 6], ["VHT", 5]]
  for (var i = 0; i < kinds.length && rate.gen === 0; i++) {
    var mm = s.match(new RegExp("\\b" + kinds[i][0] + "-MCS (\\d+)"))
    if (!mm) continue
    rate.gen = kinds[i][1]
    rate.mcs = parseInt(mm[1], 10)
    var nss = s.match(new RegExp("\\b" + kinds[i][0] + "-NSS (\\d+)"))
    if (nss) rate.nss = parseInt(nss[1], 10)
  }
  if (rate.gen === 0 && (m = s.match(/(?:^|\s)MCS (\d+)/))) {
    // HT numbers its MCS across streams: 0-7 one stream, 8-15 two...
    rate.gen = 4
    rate.mcs = parseInt(m[1], 10)
    rate.nss = Math.floor(rate.mcs / 8) + 1
  }
  if ((m = s.match(/\b(\d+)MHz\b/))) rate.width = parseInt(m[1], 10)
  return rate
}

// `iw dev IF link` + `iw dev IF info` + `iw dev IF get power_save`.
// null when the card is not associated.
function parseLink(linkRaw, infoRaw, powerRaw) {
  var link = String(linkRaw || "")
  var m
  if (!/^Connected to/m.test(link)) return null
  var out = { ssid: "", freq: 0, band: "", channel: 0, width: 0, rx: null, tx: null, txpower: 0, powerSave: "" }
  if ((m = link.match(/SSID: (.*)/))) out.ssid = Model.decodeIwSsid(m[1])
  if ((m = link.match(/signal:\s*(-?\d+)/))) out.dbm = parseInt(m[1], 10)
  if ((m = link.match(/freq:\s*([\d.]+)/))) out.freq = Math.round(parseFloat(m[1]))
  if ((m = link.match(/rx bitrate:(.*)/))) out.rx = parseRate(m[1])
  if ((m = link.match(/tx bitrate:(.*)/))) out.tx = parseRate(m[1])
  out.band = bandForFreq(out.freq)
  out.channel = channelForFreq(out.freq)

  var info = String(infoRaw || "")
  if ((m = info.match(/channel (\d+) \(\d+ MHz\), width: (\d+) MHz/))) {
    out.channel = parseInt(m[1], 10)
    out.width = parseInt(m[2], 10)
  }
  if ((m = info.match(/txpower ([\d.]+) dBm/))) out.txpower = Math.round(parseFloat(m[1]))
  if (!out.width) out.width = Math.max(out.rx ? out.rx.width : 0, out.tx ? out.tx.width : 0)

  if ((m = String(powerRaw || "").match(/Power save:\s*(on|off)/))) out.powerSave = m[1]
  out.generation = Math.max(out.rx ? out.rx.gen : 0, out.tx ? out.tx.gen : 0)
  return out
}

// `nmcli -t -f WIFI-PROPERTIES device show`: the bands the card can use.
function parseCaps(raw) {
  var text = String(raw || "")
  var bands = []
  if (/2GHZ:yes/.test(text)) bands.push("2.4")
  if (/5GHZ:yes/.test(text)) bands.push("5")
  if (/6GHZ:yes/.test(text)) bands.push("6")
  return bands
}

// NetworkManager's cached scan (terse FREQ:SIGNAL:SSID): the best percent
// each band of `ssid` was heard at.
function scanBands(raw, ssid) {
  var bands = {}
  var lines = String(raw || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    if (lines[i] === "") continue
    var f = splitTerse(lines[i])
    if (f.length < 3 || f.slice(2).join(":") !== ssid) continue
    var band = bandForFreq(parseInt(f[0], 10))
    var pct = parseInt(f[1], 10)
    if (band === "" || isNaN(pct)) continue
    if (bands[band] === undefined || pct > bands[band]) bands[band] = pct
  }
  return bands
}

// Thresholds in dBm, as Wi-Fi survey tools grade them.
function qualityWord(dbm) {
  if (dbm === undefined) return ""
  if (dbm >= -55) return Strings.T("Ótimo")
  if (dbm >= -67) return Strings.T("Bom")
  if (dbm >= -75) return Strings.T("Fraco")
  return Strings.T("Muito fraco")
}

// "ok" | "warn" | "bad": the panel maps it to a colour.
function qualityTone(dbm) {
  if (dbm === undefined || dbm >= -67) return "ok"
  return dbm >= -75 ? "warn" : "bad"
}

function generationName(gen) {
  return gen >= 4 ? "Wi-Fi " + gen : ""
}

function protocolName(gen) {
  return ({ 7: "802.11be", 6: "802.11ax", 5: "802.11ac", 4: "802.11n" })[gen] || "802.11a/g"
}

function bandName(band) {
  return band ? Model.bandLabel(band) : ""
}

function rateText(rate) {
  if (!rate) return "--"
  var v = rate.mbps
  return Model.decimal(v % 1 === 0 ? String(v) : v.toFixed(1)) + " Mbit/s"
}

function mcsText(rate) {
  if (!rate || rate.mcs < 0) return "--"
  var streams = rate.nss > 0 ? " · " + rate.nss + " " + Strings.T(rate.nss === 1 ? "fluxo" : "fluxos") : ""
  return "MCS " + rate.mcs + streams
}

// "Wi-Fi 5 · 5 GHz · canal 44 · 80 MHz": the line under the section title.
function summary(link) {
  if (!link || !link.freq) return ""
  var parts = []
  var gen = generationName(link.generation)
  if (gen) parts.push(gen)
  if (link.band) parts.push(bandName(link.band))
  if (link.channel) parts.push(Strings.T("canal ") + link.channel)
  if (link.width) parts.push(link.width + " MHz")
  return parts.join(" · ")
}

if (typeof module !== "undefined") {
  module.exports = {
    bandForFreq: bandForFreq, channelForFreq: channelForFreq, bandFromNm: bandFromNm,
    splitTerse: splitTerse, parseStatus: parseStatus, parseRate: parseRate,
    parseLink: parseLink, parseCaps: parseCaps, scanBands: scanBands,
    qualityWord: qualityWord, qualityTone: qualityTone, generationName: generationName,
    protocolName: protocolName, rateText: rateText, mcsText: mcsText, summary: summary
  }
}

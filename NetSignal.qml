import QtQuick
import Quickshell
import Quickshell.Io
import "Model.js" as Model

// Signal readout while the panel is open on Wi-Fi: polls scripts/signal.sh and
// publishes on the panel `signalInfo` (the link: dBm, percent, frequency,
// channel, bitrates) and `bandHeard` (band -> {pct, at}, the best percent each
// band of this SSID was last heard at). A weak 5 GHz radio drops out of most
// scans, so a band stays on offer for a few minutes after it was last heard;
// the panel merges these into `bandAvailable` (NetState.mergeBands).
Item {
  id: reader
  // The panel (Panel.qml): state, actions and cursor.
  property var panel

  visible: false
  width: 0
  height: 0

  readonly property string script: String(Qt.resolvedUrl("scripts/signal.sh")).replace(/^file:\/\//, "")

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

  // nmcli's terse mode escapes ':' and '\' inside values; split on the bare
  // colons only, so an SSID holding a colon is reassembled verbatim.
  function splitTerse(line) {
    var safe = line.replace(/\\\\/g, "\u0002").replace(/\\:/g, "\u0001")
    return safe.split(":").map(function(field) {
      return field.replace(/\u0001/g, ":").replace(/\u0002/g, "\\")
    })
  }

  function parse(raw) {
    var parts = String(raw || "").split(/^--$/m)
    var link = parts[0] || ""
    var scan = parts.length > 1 ? parts[1] : ""
    var info = {}
    var m

    if ((m = link.match(/SSID: (.*)/))) info.ssid = Model.decodeIwSsid(m[1])
    if ((m = link.match(/signal:\s*(-?\d+)/))) info.dbm = parseInt(m[1])
    if ((m = link.match(/freq:\s*([\d.]+)/))) info.freq = Math.round(parseFloat(m[1]))
    if ((m = link.match(/rx bitrate:\s*([\d.]+)/))) info.rx = parseFloat(m[1])
    if ((m = link.match(/tx bitrate:\s*([\d.]+)/))) info.tx = parseFloat(m[1])
    if (!info.ssid || info.freq === undefined) return null

    info.band = bandForFreq(info.freq)
    info.channel = channelForFreq(info.freq)

    // Best percent per band for this SSID, and for the frequency in use.
    var bands = {}
    var lines = scan.split("\n")
    for (var i = 0; i < lines.length; i++) {
      if (lines[i] === "") continue
      var f = splitTerse(lines[i])
      if (f.length < 3 || f.slice(2).join(":") !== info.ssid) continue
      var mhz = parseInt(f[0])
      var pct = parseInt(f[1])
      if (isNaN(mhz) || isNaN(pct)) continue
      var band = bandForFreq(mhz)
      if (band !== "" && (bands[band] === undefined || pct > bands[band])) bands[band] = pct
      if (mhz === info.freq && (info.pct === undefined || pct > info.pct)) info.pct = pct
    }
    // Not in the cache this tick: fall back to NetworkManager's own scale.
    if (info.pct === undefined && info.dbm !== undefined)
      info.pct = Math.max(0, Math.min(100, 2 * (info.dbm + 100)))
    if (info.band !== "" && bands[info.band] === undefined) bands[info.band] = info.pct

    return { info: info, bands: bands }
  }

  function apply(raw) {
    var result = parse(raw)
    if (!result) {
      // Mid-reconnect (a band change) there is no link; keep the last reading.
      if (!reader.panel.bandBusy) reader.panel.signalInfo = ({})
      return
    }

    var now = Date.now()
    var previous = reader.panel.bandHeard || {}
    var heard = {}
    // A different network starts over: its bands are not the old one's.
    if (reader.panel.signalInfo.ssid === result.info.ssid) {
      for (var b in previous)
        if (now - previous[b].at < reader.panel.bandMemoryMs) heard[b] = previous[b]
    }
    for (var band in result.bands) heard[band] = { pct: result.bands[band], at: now }

    reader.panel.signalInfo = result.info
    reader.panel.bandHeard = heard
    reader.panel.mergeBands()
  }

  Process {
    id: signalProc
    command: ["sh", reader.script]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: reader.apply(text)
    }
  }

  Timer {
    interval: 2500
    repeat: true
    triggeredOnStart: true
    running: reader.panel.opened && (reader.panel.kind === "wifi" || reader.panel.bandBusy)
    onTriggered: if (!signalProc.running) signalProc.running = true
  }
}

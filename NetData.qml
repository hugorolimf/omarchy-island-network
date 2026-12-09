import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import "Card.js" as Card
import "Metrics.js" as Metrics

// Second layer (see NetState): the panel's reads. One process,
// scripts/status.sh, and only while the panel is open: a light read every
// `tickMs` (traffic, ping, the Wi-Fi link) and a full one (saved profile,
// card bands, cached scan) when NetworkManager reports a change. Requests
// that land while a read runs are merged into the next one, so reads never
// overlap; closing the panel stops the read in flight.
NetState {
  id: root

  readonly property int tickMs: 2000
  readonly property string statusScript: scriptPath("status.sh")
  property bool wantFull: false
  property bool wantDns: false
  // A full read (profile, card, cached scan) running, and when the last one
  // answered: what the list header shows as "updating" and "updated".
  property bool fullReading: false
  property double updatedAt: 0

  function scriptPath(name) {
    return String(Qt.resolvedUrl("scripts/" + name)).replace(/^file:\/\//, "")
  }

  // Asks for a read soon. `full` adds the profile, card and scan; `dns`
  // the DNS provider. Ignored while closed.
  function requestStatus(full, dns) {
    if (!opened) return
    if (full) wantFull = true
    if (dns) wantDns = true
    statusSoon.restart()
  }

  function runStatus() {
    if (!opened || statusProc.running) return
    var mode = wantDns ? "open" : (wantFull ? "full" : "link")
    wantFull = false
    wantDns = false
    fullReading = mode !== "link"
    statusProc.command = ["sh", statusScript, mode, wifiInterface]
    statusProc.running = true
    statusTick.restart()
  }

  function startReads() {
    wantFull = true
    wantDns = true
    runStatus()
  }

  function stopReads() {
    statusSoon.stop()
    wantFull = false
    wantDns = false
    if (statusProc.running) statusProc.running = false
    // The next open starts its rates and pings from scratch instead of
    // computing a fake rate from a sample taken minutes ago.
    prevSampleTime = 0
    downloadRate = 0
    uploadRate = 0
    pingIface = ""
    routerPingSamples = []
    internetPingSamples = []
    routerPingLatency = -1
    internetPingLatency = -1
    internetPingPacketLoss = 0
  }

  // NetworkManager's own events: what changed decides when to read again.
  onKindChanged: requestStatus(true)
  onConnectedWifiNetworkChanged: requestStatus(true)
  onWifiEnabledChanged: requestStatus(true)
  Connections {
    target: root.wifiDevice
    function onStateChanged() { root.requestStatus(true) }
  }

  function applyStatus(raw) {
    if (!opened) return
    var status = Card.parseStatus(raw)
    var next = status.kv
    var link = status.blocks.link !== undefined
      ? Card.parseLink(status.blocks.link, status.blocks.info, status.blocks.powersave)
      : null
    if (link && next.type === "wifi" && next.iface === wifiInterface) next.ssid = link.ssid

    // A band or power-save change tears the link down and brings it back.
    // The last good reading stands until it settles; a real disconnect is
    // still shown, because nothing is in flight then.
    if (!(linkBusy && !next.iface)) {
      info = next
      updateThroughput(next)
      updatePingLatency(next)
    }
    applyLink(link)
    if (status.blocks.profile !== undefined) applyProfile(status)
    if (status.blocks.dns !== undefined) dnsProvider = status.blocks.dns.trim() || "DHCP"
  }

  function applyLink(link) {
    if (!link) {
      if (!linkBusy) {
        wifiLink = ({})
        bandCurrent = ""
      }
      return
    }
    // A different network starts over: its bands are not the old one's.
    if (wifiLink.ssid !== link.ssid) bandHeard = ({})
    wifiLink = link
    bandCurrent = link.band
    if (link.band !== "" && signalStrength >= 0) hearBands(link.ssid, makeBand(link.band, signalStrength))
    else mergeBands()
  }

  function makeBand(band, pct) {
    var bands = {}
    bands[band] = pct
    return bands
  }

  function applyProfile(status) {
    var profile = Card.parseStatus(status.blocks.profile).kv
    var caps = Card.parseCaps(status.blocks.caps)
    if (caps.length > 0) cardBands = caps
    if (profile.uuid) {
      profileUuid = profile.uuid
      profilePowerSave = profile.powersave || ""
      if (!bandBusy) bandSelected = Card.bandFromNm(profile.band || "")
    } else if (!linkBusy) {
      profileUuid = ""
      profilePowerSave = ""
      bandSelected = "auto"
    }
    if (wifiLink.ssid) hearBands(wifiLink.ssid, Card.scanBands(status.blocks.scan, wifiLink.ssid))
  }

  // Remembers when each band of `ssid` was last heard, at what percent.
  function hearBands(ssid, bands) {
    var now = Date.now()
    var heard = {}
    for (var b in bandHeard)
      if (now - bandHeard[b].at < bandMemoryMs) heard[b] = bandHeard[b]
    for (var band in bands) heard[band] = { pct: bands[band], at: now }
    bandHeard = heard
    mergeBands()
  }

  function updateThroughput(next) {
    var state = Metrics.throughputState({
      prevIface: prevIface,
      prevRxBytes: prevRxBytes,
      prevTxBytes: prevTxBytes,
      prevSampleTime: prevSampleTime,
      downloadRate: downloadRate,
      uploadRate: uploadRate
    }, next, Date.now() / 1000)

    prevIface = state.prevIface
    prevRxBytes = state.prevRxBytes
    prevTxBytes = state.prevTxBytes
    prevSampleTime = state.prevSampleTime
    downloadRate = state.downloadRate
    uploadRate = state.uploadRate
  }

  function updatePingLatency(next) {
    var state = Metrics.pingLatencyState({
      pingIface: pingIface,
      routerPingSamples: routerPingSamples,
      internetPingSamples: internetPingSamples
    }, next, pingHistoryWindow, pingAverageWindow)

    pingIface = state.pingIface
    routerPingSamples = state.routerPingSamples
    internetPingSamples = state.internetPingSamples
    routerPingLatency = state.routerPingLatency
    internetPingLatency = state.internetPingLatency
    internetPingPacketLoss = state.internetPingPacketLoss
  }

  function formatBytes(bytes) { return Metrics.formatBytes(bytes) }
  function formatRate(bytesPerSec) { return Metrics.formatRate(bytesPerSec) }
  function formatPingLatency(ms) { return Metrics.formatPingLatency(ms, hasInternetPing) }
  function formatPacketLoss(percent) { return Metrics.formatPacketLoss(percent, hasInternetPing) }

  Process {
    id: statusProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyStatus(text)
    }
    // A request that came in during the read runs right after it.
    onExited: {
      if (root.fullReading) root.updatedAt = Date.now()
      root.fullReading = false
      if (root.wantFull || root.wantDns) statusSoon.restart()
    }
  }

  // Coalesces bursts of events (a reconnect fires several) into one read.
  Timer {
    id: statusSoon
    interval: 150
    onTriggered: root.runStatus()
  }

  Timer {
    id: statusTick
    interval: root.tickMs
    repeat: true
    running: root.opened
    onTriggered: root.runStatus()
  }

  // Safety net for changes NetworkManager doesn't announce to us (a profile
  // edited elsewhere): a full read now and then while open.
  Timer {
    interval: 20000
    repeat: true
    running: root.opened
    onTriggered: root.requestStatus(true)
  }
}

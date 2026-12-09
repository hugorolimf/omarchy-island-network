import QtQuick
import Quickshell
import Quickshell.Networking
import "Model.js" as Model

// Third layer (see NetState): the Wi-Fi list. NetworkManager's scan arrives
// through Quickshell.Networking (no process); the rows are primitive
// snapshots kept in a stable order (Model.orderRows) and mirrored into
// `networkModel` with insert/move/remove, so the ListView keeps its
// delegates and animates real moves instead of rebuilding every row.
NetData {
  id: root

  // Rows in the order shown; roles: ssid, connected, known, group,
  // strength (percent), security.
  property ListModel networkModel: ListModel {}
  // { ssid: ranking signal } of the last sync (see Model.orderRows).
  property var signalRank: ({})
  // A row only changes places when its signal moved this much (percent).
  readonly property int reorderThreshold: 12
  // While the first scan after opening runs, a network missing from the
  // first answer keeps its row, so the list doesn't empty and refill.
  property bool keepMissing: false
  // When the scan was asked for: a burst sooner than `scanMinMs` after it is
  // NetworkManager's old list, not the scan's answer.
  property real scanStartedAt: 0
  readonly property int scanMinMs: 1200

  onOpenedChanged: {
    if (opened) {
      startReads()
      scanSettled = wifiNetworks.length > 0
      keepMissing = true
      syncWifiNetworks()
      refresh(true)
      selectedIndex = wifiNetworks.length > 0 ? 0 : -1
      wifiActionFocused = false
      focusSection = wifiNetworks.length > 0 ? "wifi" : "dns"
      var idx = dnsProviders.indexOf(dnsProvider)
      dnsIndex = idx >= 0 ? idx : 0
      root.syncBandIndex()
      cursorActive = false
    } else {
      // Drop a restart armed by this open: without it a close/reopen inside
      // the window re-enables the scanner almost at once.
      scanRestart.stop()
      scanTimeout.stop()
      syncSoon.stop()
      scanning = false
      keepMissing = false
      stopReads()
      setScannerEnabled(false)
    }
  }

  onWifiDeviceChanged: {
    setScannerEnabled(true)
    syncSoon.restart()
  }

  onWifiNetworkObjectsChanged: syncSoon.restart()

  Component.onDestruction: {
    if (scannerDevice) scannerDevice.scannerEnabled = false
  }

  function setScannerEnabled(enabled) {
    var nextDevice = opened ? wifiDevice : null
    if (scannerDevice && scannerDevice !== nextDevice) scannerDevice.scannerEnabled = false
    scannerDevice = nextDevice
    if (scannerDevice) scannerDevice.scannerEnabled = enabled
  }

  // Reads everything again; `scanWifi` also asks the card for a fresh scan
  // (R, the refresh button, opening the panel). Closed, it does nothing:
  // action completions and timeouts call it too.
  function refresh(scanWifi) {
    if (!opened) return
    requestStatus(true)
    if (!wifiDevice) return
    if (scanWifi) {
      scanning = true
      scanStartedAt = Date.now()
      scanTimeout.restart()
      // Off, then on a beat later: the scanner starts a fresh scan, and the
      // PHY scan stays out of the frame that opens the panel.
      setScannerEnabled(false)
      scanRestart.restart()
    } else {
      setScannerEnabled(true)
    }
  }

  function syncWifiNetworks() {
    var networks = wifiNetworkObjects || []
    var rows = []
    for (var i = 0; i < networks.length; i++) {
      var network = networks[i]
      if (!network) continue
      root.checkActionCompletion(network)
      var row = Model.wifiRow(network)
      if (row) rows.push(row)
    }
    // Closed, the list isn't drawn: only the action bookkeeping above runs.
    if (!opened) return
    if (keepMissing) rows = rows.concat(missingRows(rows))
    var ordered = Model.orderRows(rows, wifiNetworks, signalRank, reorderThreshold)
    signalRank = ordered.rank
    applyModel(ordered.rows)
    wifiNetworks = ordered.rows
    if (ordered.rows.length > 0) scanSettled = true
  }

  // Rows shown before that the current answer lacks.
  function missingRows(rows) {
    var present = {}
    for (var i = 0; i < rows.length; i++) present[rows[i].ssid] = true
    return wifiNetworks.filter(function(row) { return !present[row.ssid] })
  }

  // Brings `networkModel` to `rows` with the fewest changes: removes,
  // inserts and moves by SSID, and sets only the roles that changed.
  function applyModel(rows) {
    var model = networkModel
    var wanted = {}
    var i
    for (i = 0; i < rows.length; i++) wanted[rows[i].ssid] = true
    for (i = model.count - 1; i >= 0; i--)
      if (!wanted[model.get(i).ssid]) model.remove(i)
    for (i = 0; i < rows.length; i++) {
      var row = rows[i]
      var at = -1
      for (var j = i; j < model.count; j++) {
        if (model.get(j).ssid === row.ssid) { at = j; break }
      }
      if (at < 0) { model.insert(i, row); continue }
      if (at !== i) model.move(at, i, 1)
      var current = model.get(i)
      for (var role in row)
        if (current[role] !== row[role]) model.setProperty(i, role, row[role])
    }
  }

  function wifiSectionTitle(index) { return Model.wifiSectionTitle(wifiNetworks, index) }

  function scanFinished() {
    scanTimeout.stop()
    scanning = false
    scanSettled = true
    updatedAt = Date.now()
    if (keepMissing) {
      keepMissing = false
      syncWifiNetworks()
    }
  }

  // Scan results arrive in bursts; one sync per burst. A burst after the
  // scanner was re-enabled is the scan answering.
  Timer {
    id: syncSoon
    interval: 200
    onTriggered: {
      root.syncWifiNetworks()
      if (root.scanning && Date.now() - root.scanStartedAt > root.scanMinMs) root.scanFinished()
      // The bands this SSID answers on come from the same scan.
      if (root.opened && root.kind === "wifi") root.requestStatus(true)
    }
  }

  Timer {
    id: scanRestart
    interval: 100
    onTriggered: if (root.opened && root.wifiDevice) root.setScannerEnabled(true)
  }

  // A scan that never answers (radio off, nothing around) stops reading as
  // one after a few seconds.
  Timer {
    id: scanTimeout
    interval: 4000
    onTriggered: root.scanFinished()
  }

  // Signal strengths change without the list changing; a light re-sync on
  // the status tick keeps the bars current (rows move only on real change).
  Timer {
    interval: root.tickMs
    repeat: true
    running: root.opened && root.wifiNetworks.length > 0
    onTriggered: root.syncWifiNetworks()
  }
}

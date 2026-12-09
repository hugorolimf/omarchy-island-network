import QtQuick
import Quickshell
import Quickshell.Networking
import "../io.github.hugorolimf.kit/ui"
import "Model.js" as Model
import "Card.js" as Card
import "Strings.js" as Strings

// First layer of the network panel: the state every other layer reads.
// Layers, bottom to top: NetState -> NetData (status reads) -> NetNetworks
// (scan list) -> NetActions (connect, forget) -> NetSettings (DNS, band,
// power save) -> NetCursor (keyboard cursor) -> Panel (bar button, popup).
// Calls up the chain go through `root.`, resolved on the finished object.
// Closed, nothing here polls: the bar icon is bound to Quickshell.Networking.
Panel {
  id: root
  moduleName: "io.github.hugorolimf.network"
  ipcTarget: "omarchy.network"
  // manageIpc: false so this panel can own the single IpcHandler the target
  // permits — needed for the toggleNetwork method (see Panel.qml).
  manageIpc: false

  // Centralized close so callers can't forget to drop the passphrase prompt.
  // Declared in the bottom layer so every layer above calls this override.
  function close() {
    root.controller.hide()
    root.cancelPasswordPrompt()
  }

  // Motion of the panel: short, one easing (Anatomy.ease) for everything.
  readonly property int motionFast: 140
  readonly property int motionMove: 180

  // The route's interface as scripts/status.sh reads it:
  // { iface, type, ip, gateway, speed, duplex, ssid, rx_bytes, tx_bytes,
  //   router_ping_ms, internet_ping_ms }
  property var info: ({})

  // Throughput: rates are deltas between successive status reads. "prev"
  // carries a timestamp so the first read after open or after an interface
  // switch doesn't manufacture a spike.
  property real prevRxBytes: 0
  property real prevTxBytes: 0
  property real prevSampleTime: 0
  property string prevIface: ""
  property real downloadRate: 0  // bytes/sec
  property real uploadRate: 0    // bytes/sec
  property string pingIface: ""
  property var routerPingSamples: []
  property var internetPingSamples: []
  property real routerPingLatency: -1
  property real internetPingLatency: -1
  property int internetPingPacketLoss: 0
  readonly property int pingHistoryWindow: 24
  readonly property int pingAverageWindow: 5
  readonly property bool hasInternetPing: internetPingSamples.length > 0
  // Stat rows stay mounted with or without data, so a late sample never
  // reflows the grid; this says whether they read numbers or "--".
  readonly property bool hasTransferStats: info.rx_bytes !== undefined && info.rx_bytes !== ""

  readonly property bool networkManagerAvailable: Networking.backend === NetworkBackendType.NetworkManager
  readonly property var networkDevices: Networking.devices ? Networking.devices.values : []
  readonly property var wifiDevice: findDevice(DeviceType.Wifi)
  readonly property string wifiInterface: wifiDevice && wifiDevice.name ? wifiDevice.name : ""
  readonly property var wifiNetworkObjects: wifiDevice && wifiDevice.networks ? wifiDevice.networks.values : []
  readonly property var connectedWifiNetwork: findConnectedWifiNetwork()
  // Rows of the Wi-Fi list, in the order shown (NetNetworks keeps
  // `networkModel` in step for the ListView).
  property var wifiNetworks: []
  property bool scanning: false
  // The first scan since the panel opened has answered (or given up).
  property bool scanSettled: false
  readonly property bool wifiStationAvailable: !!wifiDevice

  // The Wi-Fi card (scripts/status.sh, Card.parseLink): band, channel,
  // width, signal, bitrates with MCS/NSS, tx power and power save.
  property var wifiLink: ({})
  // The bands the card can use; empty until NetworkManager says.
  property var cardBands: []
  // The active Wi-Fi profile: UUID, its band pin and power-save setting.
  property string profileUuid: ""
  property string profilePowerSave: ""
  // The details under the link summary, open or folded (kept while the
  // shell runs).
  property bool detailsOpen: false

  property string dnsProvider: ""
  property string pendingDnsProvider: ""
  // `bandCurrent` is the band the radio is on; `bandSelected` the pinned
  // choice ("auto" when nothing is pinned).
  property string bandCurrent: ""
  property string bandSelected: "auto"
  property var bandAvailable: []
  property string pendingBand: ""
  // "on" | "off" while a power-save change is in flight.
  property string pendingPowerSave: ""
  // `bandHeard`: band -> {pct, at}, the best percent each band of this SSID
  // was heard at. A weak 5 GHz radio drops out of most scans, so a band
  // heard within `bandMemoryMs` stays on offer.
  property var bandHeard: ({})
  readonly property int bandMemoryMs: 180000

  function mergeBands() {
    var now = Date.now()
    var list = []
    for (var band in bandHeard)
      if (now - bandHeard[band].at < bandMemoryMs) list.push(band)
    if (bandCurrent !== "" && list.indexOf(bandCurrent) < 0) list.push(bandCurrent)
    // A band the card can't use is never offered (no 6 GHz on most cards).
    if (cardBands.length > 0) list = list.filter(function(b) { return cardBands.indexOf(b) >= 0 || b === bandCurrent })
    list.sort(function(a, b) { return parseFloat(a) - parseFloat(b) })
    if (String(list) !== String(bandAvailable)) bandAvailable = list
  }

  function bandPercent(band) {
    var heard = bandHeard[band]
    return heard ? heard.pct : -1
  }

  function signalColor(dbm) {
    var tone = Card.qualityTone(dbm)
    return tone === "ok" ? Anatomy.strong : tone === "warn" ? Anatomy.amber : Anatomy.red
  }

  // Per-row in-flight state. `actionSsid` names the row whose action is
  // running ("Connecting…" / "Disconnecting…" / "Forgetting…").
  // `passwordSsid` is the row open for a passphrase; it stays open across
  // scans so the input the user is typing into never collapses. Rows gate on
  // the matching `*Kind`/`*Reason` being non-empty so a hidden-SSID row
  // (ssid == "") doesn't collide with the "" defaults.
  property string actionSsid: ""
  property string actionKind: ""  // "connect" | "disconnect" | "forget"
  property string failureSsid: ""
  property string failureReason: ""
  property string passwordSsid: ""
  property string passwordText: ""
  property string identityText: ""
  property string domainText: ""

  // ConnectionFailReason values as a plain object, so Model.js stays pure JS.
  readonly property var connectionFailReasons: ({
    NoSecrets: ConnectionFailReason.NoSecrets,
    WifiAuthTimeout: ConnectionFailReason.WifiAuthTimeout,
    WifiNetworkLost: ConnectionFailReason.WifiNetworkLost,
    WifiClientDisconnected: ConnectionFailReason.WifiClientDisconnected,
    WifiClientFailed: ConnectionFailReason.WifiClientFailed
  })

  // True while any Wi-Fi action is mid-flight; rows disable themselves on it.
  readonly property bool busy: actionKind !== ""

  // Keyboard cursor (NetCursor): one highlighted spot across the panel,
  // located by `focusSection` + the section's own index.
  property int selectedIndex: -1
  property bool wifiActionFocused: false
  property bool cursorActive: false
  property string focusSection: "dns"  // "header" | "card" | "band" | "dns" | "wifi"
  property int headerIndex: 0
  // 0: the details switch, 1: power save (only while the details are open).
  property int cardIndex: 0
  readonly property bool canDisconnect: !!connectedWifiNetwork
  readonly property bool canShareWifi: info.type === "wifi" && canShareNetwork(connectedWifiNetwork)
  // The switch is the Wi-Fi radio, so it only exists when there is one.
  readonly property bool canToggleWifi: networkManagerAvailable && wifiStationAvailable
  readonly property int qrHeaderIndex: canShareWifi ? 0 : -1
  readonly property int speedHeaderIndex: canRunSpeedTest ? (canShareWifi ? 1 : 0) : -1
  readonly property int toggleHeaderIndex: canToggleWifi ? (canShareWifi ? 1 : 0) + (canRunSpeedTest ? 1 : 0) : -1
  readonly property int headerActionCount: (canShareWifi ? 1 : 0) + (canRunSpeedTest ? 1 : 0) + (canToggleWifi ? 1 : 0)
  readonly property bool qrHeaderHasCursor: cursorActive && focusSection === "header" && headerIndex === qrHeaderIndex
  readonly property bool speedHeaderHasCursor: cursorActive && focusSection === "header" && headerIndex === speedHeaderIndex
  readonly property bool toggleHeaderHasCursor: cursorActive && focusSection === "header" && headerIndex === toggleHeaderIndex
  readonly property string toggleHint: Networking.wifiEnabled ? Strings.T("Desligar o Wi-Fi") : Strings.T("Ligar o Wi-Fi")
  // Provider keys are what omarchy-dns takes; dnsLabels is what the pills say.
  readonly property var dnsProviders: ["DHCP", "Cloudflare", "Google", "Custom"]
  readonly property var dnsLabels: ({ DHCP: Strings.T("Automático"), Cloudflare: "Cloudflare", Google: "Google", Custom: "Manual" })
  property int dnsIndex: 0

  // A band or power-save change reconnects: `kind` stops being "wifi" for a
  // second or two, and without this the Wi-Fi sections would vanish and
  // rebuild, and the last good readings would blank mid-change.
  readonly property bool bandBusy: pendingBand !== ""
  readonly property bool linkBusy: bandBusy || pendingPowerSave !== ""
  readonly property bool canSelectBand: kind === "wifi" || linkBusy
  // While a change is in flight, show what was asked for, so the switch
  // answers the click at once; NetSettings puts it back if it failed.
  readonly property string bandEffective: pendingBand !== "" ? pendingBand : bandSelected
  readonly property bool bandPinned: bandEffective !== "auto"
  readonly property bool bandPillsVisible: canSelectBand && bandAvailable.length > 0
  readonly property string bandSectionTitle: Model.bandSectionTitle(bandEffective, bandCurrent)
  property int bandIndex: 0
  // The band section's two cursor rows: the Automatic switch, then the pills.
  property bool bandAutoFocused: true
  readonly property string powerSaveState: pendingPowerSave !== "" ? pendingPowerSave : (wifiLink.powerSave || "")
  readonly property bool canTogglePowerSave: wifiInterface !== "" && profileUuid !== "" && powerSaveState !== ""
  // The speed test needs an interface to test.
  readonly property bool canRunSpeedTest: !!info.iface

  // Bar pill state, from NetworkManager's own events (no polling). Wired
  // wins when both are up, matching the default-route device.
  readonly property var wiredDevice: findDevice(DeviceType.Wired)
  readonly property string kind: {
    if (wiredDevice && wiredDevice.connected) return "ethernet"
    if (connectedWifiNetwork) return "wifi"
    return "disconnected"
  }
  // For Island Bar: Wi-Fi switched off (red and slashed) vs. joined to nothing.
  readonly property bool wifiEnabled: Networking.wifiEnabled
  readonly property int signalStrength: connectedWifiNetwork
    ? Math.round((connectedWifiNetwork.signalStrength || 0) * 100)
    : -1
  readonly property string icon: Model.connectionIcon(kind, signalStrength)

  // Set when a saved enterprise profile needs the server confirmed before it
  // reconnects (see NetActions.connectSaved).
  property string unverifiedSsid: ""
  property string unverifiedUuid: ""
  // Networks whose saved profile the guard paused (see Entry.qml).
  property var legacySsids: []

  // scannerEnabled lives on the shared WifiDevice, which has no reference
  // counting, and a bar widget is instantiated once per monitor. Tracking the
  // device this instance turned scanning on for keeps the release correct
  // when the panel closes, the device is replaced, or the widget is destroyed.
  property var scannerDevice: null

  // Prefer a connected device: a machine can expose several NICs of the same
  // type, and the first-enumerated one may be carrierless.
  function findDevice(type) {
    var devices = networkDevices || []
    var fallback = null
    for (var i = 0; i < devices.length; i++) {
      var device = devices[i]
      if (!device || device.type !== type) continue
      if (device.connected) return device
      if (!fallback) fallback = device
    }
    return fallback
  }

  function findConnectedWifiNetwork() {
    var networks = wifiNetworkObjects || []
    for (var i = 0; i < networks.length; i++) {
      if (networks[i] && networks[i].connected) return networks[i]
    }
    return null
  }

  function canShareNetwork(net) {
    if (!net || !net.connected) return false
    return net.security !== WifiSecurityType.Wpa2Eap && net.security !== WifiSecurityType.WpaEap
  }
}

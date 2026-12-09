import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import "../io.github.hugorolimf.kit/ui"
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model
import "Strings.js" as Strings

// First layer of the network panel: the state every other layer reads.
// Layers, bottom to top: NetState -> NetData (polling, parsing) ->
// NetActions (connect, DNS, band) -> NetCursor (keyboard cursor) -> Panel
// (bar button, popup). Calls up the chain go through `root.`, resolved on
// the finished object.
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

  // Live connection details from `ip` / /sys / iw.
  property var info: ({})  // { iface, type, ip, prefix, gateway, speed, duplex, ssid, signal, freq, bitrate, rx_bytes, tx_bytes, router_ping_ms, internet_ping_ms }

  // Throughput tracking. Rates are computed as deltas between successive
  // `omarchy-network-status --verbose` samples (~1.5s apart via detailsPoll).
  // We hold "prev" alongside a timestamp so the first sample after open or
  // after an interface switch doesn't manufacture a spike.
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
  // Every stat row stays mounted whether or not there is data behind it, so a
  // sample arriving late never reflows the grid. This says whether the numbers
  // are real yet or the row should read "--".
  readonly property bool hasTransferStats: info.rx_bytes !== undefined
  property int connectionPhraseIndex: 0
  readonly property var connectionPhrases: [
    Strings.T("Ligando os bits"),
    Strings.T("Cuidando dos pacotes"),
    Strings.T("Ordenando quadros"),
    Strings.T("Carregando bytes"),
    Strings.T("Roteando migalhas"),
    Strings.T("Contando colisões"),
    Strings.T("Dobrando a luz"),
  ]
  readonly property string connectionPhrase: connectionPhrases[connectionPhraseIndex % connectionPhrases.length]
  readonly property bool networkManagerAvailable: Networking.backend === NetworkBackendType.NetworkManager
  readonly property var networkDevices: Networking.devices ? Networking.devices.values : []
  readonly property var wifiDevice: findDevice(DeviceType.Wifi)
  readonly property var wifiNetworkObjects: wifiDevice && wifiDevice.networks ? wifiDevice.networks.values : []
  readonly property var connectedWifiNetwork: findConnectedWifiNetwork()
  property var wifiNetworks: []
  property bool scanning: false
  property bool wifiStationAvailable: false
  property string dnsProvider: ""
  property string pendingDnsProvider: ""
  // Wi-Fi band state from `omarchy-network-band`. `bandCurrent` is the band
  // the radio is actually on; `bandSelected` is the pinned choice ("auto" when
  // nothing is pinned), and the two differ whenever Auto is in effect.
  property string bandCurrent: ""
  property string bandSelected: "auto"
  property var bandAvailable: []
  property string pendingBand: ""
  // `bandScanned` is what omarchy-network-band saw in NetworkManager's scan
  // cache; NetSignal adds `bandHeard` (band -> {pct, at}) and `signalInfo`
  // (the link: dbm, pct, freq, channel, rx, tx). A band heard within
  // `bandMemoryMs` stays on offer, since a weak radio misses most scans.
  property var bandScanned: []
  property var bandHeard: ({})
  property var signalInfo: ({})
  readonly property int bandMemoryMs: 180000

  function mergeBands() {
    var now = Date.now()
    var list = bandScanned.slice()
    for (var band in bandHeard)
      if (now - bandHeard[band].at < bandMemoryMs && list.indexOf(band) < 0) list.push(band)
    if (bandCurrent !== "" && list.indexOf(bandCurrent) < 0) list.push(bandCurrent)
    list.sort(function(a, b) { return parseFloat(a) - parseFloat(b) })
    if (String(list) !== String(bandAvailable)) bandAvailable = list
  }

  function bandPercent(band) {
    var heard = bandHeard[band]
    return heard ? heard.pct : -1
  }

  // Thresholds in dBm, as Wi-Fi survey tools grade them.
  function signalQuality(dbm) {
    if (dbm === undefined) return ""
    if (dbm >= -55) return Strings.T("Ótimo")
    if (dbm >= -67) return Strings.T("Bom")
    if (dbm >= -75) return Strings.T("Fraco")
    return Strings.T("Muito fraco")
  }

  function signalColor(dbm) {
    if (dbm === undefined || dbm >= -67) return Anatomy.strong
    return dbm >= -75 ? Anatomy.amber : Anatomy.red
  }

  // Per-row in-flight state. `actionSsid` flips on for the row whose action
  // is currently running so it can render "Connecting…" / "Disconnecting…" /
  // "Forgetting…". `passwordSsid` is the row currently expanded into
  // password-entry mode; we keep it open across refresh cycles so a slow scan
  // doesn't collapse the input the user is typing into. Rows must gate
  // comparisons on the matching `*Kind`/`*Reason` being non-empty so a
  // hidden-SSID row (ssid == "") doesn't collide with the "" defaults.
  property string actionSsid: ""
  property string actionKind: ""  // "connect" | "disconnect" | "forget"
  property string failureSsid: ""
  property string failureReason: ""
  property string passwordSsid: ""
  property string passwordText: ""
  property string identityText: ""
  property string domainText: ""

  // ConnectionFailReason values as a plain object, so Model.js helpers stay
  // pure JS and Node-testable.
  readonly property var connectionFailReasons: ({
    NoSecrets: ConnectionFailReason.NoSecrets,
    WifiAuthTimeout: ConnectionFailReason.WifiAuthTimeout,
    WifiNetworkLost: ConnectionFailReason.WifiNetworkLost,
    WifiClientDisconnected: ConnectionFailReason.WifiClientDisconnected,
    WifiClientFailed: ConnectionFailReason.WifiClientFailed
  })

  // True while any wifi action is mid-flight. Rows
  // disable themselves on this so clicks on the other rows don't silently
  // no-op against runNetworkAction's serialized guard.
  readonly property bool busy: actionKind !== ""

  // Index into `wifiNetworks` for keyboard navigation. -1 = no selection.
  property int selectedIndex: -1
  property bool wifiActionFocused: false
  property bool cursorActive: false

  // Keyboard focus zone for the panel. j/k crosses row boundaries:
  // header actions ⇄ band ⇄ DNS row ⇄ Wi-Fi networks. h/l move
  // within header actions, band pills, or DNS providers.
  property string focusSection: "dns"  // "header" | "band" | "dns" | "wifi"
  property int headerIndex: 0
  readonly property bool canDisconnect: !!connectedWifiNetwork
  readonly property bool headerHasDisconnect: false
  readonly property bool canShareWifi: info.type === "wifi" && canShareNetwork(connectedWifiNetwork)
  // The hero switch is the Wi-Fi radio, so it only exists when there is a
  // radio to switch. On a wired box it would otherwise sit there reading
  // "off" beside a perfectly live Ethernet connection.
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
  // `bandBusy` keeps the section mounted across the reconnect a band change
  // causes: `kind` stops being "wifi" for a second or two in the middle of it,
  // and without this the whole segment would vanish and rebuild itself.
  // Worth showing when there is a real choice, or when a pin is in force even
  // though only one band answers right now -- otherwise the Automatic switch
  // vanishes and the pin becomes unclearable from the panel.
  // Shown on any Wi-Fi link: it carries the signal readout, and the bands the
  // network was heard on are there to pick even when only one answers now.
  readonly property bool canSelectBand: kind === "wifi" || bandBusy
  // While a change is in flight, show the state that was asked for rather than
  // the one still in force, so the row answers the click immediately instead of
  // after the reconnect. actionProc puts it back if the change failed.
  readonly property string bandEffective: pendingBand !== "" ? pendingBand : bandSelected
  readonly property bool bandPinned: bandEffective !== "auto"
  // The pills stay on screen under Automatic too, each with the signal its
  // band arrives at, so the choice can be made by looking.
  readonly property bool bandPillsVisible: canSelectBand && bandAvailable.length > 0
  readonly property string bandSectionTitle: Model.bandSectionTitle(bandEffective, bandCurrent)
  readonly property bool bandBusy: pendingBand !== ""
  // The speed test needs an interface to test, so its hero action only
  // appears once there is one.
  readonly property bool canRunSpeedTest: !!info.iface
  property int bandIndex: 0
  // The band section has up to two cursor rows: the Automatic switch on the
  // header line, then the pills. Same shape as wifiActionFocused.
  property bool bandAutoFocused: true

  // Bar pill state, derived from the native NetworkManager service so the
  // icon reflects connection changes without polling. Wired is preferred
  // when both are up, matching the default-route device.
  readonly property var wiredDevice: findDevice(DeviceType.Wired)
  readonly property string kind: {
    if (wiredDevice && wiredDevice.connected) return "ethernet"
    if (connectedWifiNetwork) return "wifi"
    return "disconnected"
  }
  // for Island Bar: Wi-Fi switched off (red and slashed) vs. joined to nothing
  readonly property bool wifiEnabled: Networking.wifiEnabled
  readonly property int signalStrength: connectedWifiNetwork
    ? Math.round((connectedWifiNetwork.signalStrength || 0) * 100)
    : -1
  readonly property string icon: Model.connectionIcon(kind, signalStrength)

  readonly property var heroPaths: {
    var I = Anatomy.icons
    if (kind === "ethernet") return { on: I.ethernet, off: "" }
    if (kind === "wifi") return wifiPaths(signalStrength)
    return { on: I.wifi1 + I.wifi2 + I.wifi3 + I.wifiDot + I.slash, off: "" }
  }

  // Set when a saved enterprise profile needs the server confirmed before it
  // reconnects (see NetActions.connectSaved).
  property string unverifiedSsid: ""
  property string unverifiedUuid: ""
  // Networks whose saved profile the guard paused (see Entry.qml).
  property var legacySsids: []

  // scannerEnabled lives on the shared WifiDevice, which has no reference
  // counting, and a bar widget is instantiated once per monitor. Tracking the
  // device this instance turned scanning on for keeps the release correct when
  // the panel closes, the device is replaced, or the widget is destroyed —
  // without a closed instance ever claiming the scanner.
  property var scannerDevice: null

  // Prefer a connected device: a machine can expose several NICs of the
  // same type (e.g. an idle onboard port alongside the active adapter),
  // and the first-enumerated one may be carrierless.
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

  // Wi-Fi bars in anatomy strokes: `on` holds the dot plus the arcs the
  // signal lights up, `off` the dimmed rest (prototype: outer arc at .35).
  function wifiPaths(strength) {
    var I = Anatomy.icons
    var s = Number(strength) || 0
    var bars = s >= 75 ? 3 : s >= 50 ? 2 : s >= 25 ? 1 : 0
    var arcs = [I.wifi1, I.wifi2, I.wifi3]
    var on = I.wifiDot
    var off = ""
    for (var i = 0; i < arcs.length; i++) {
      if (i < bars) on += arcs[i]
      else off += arcs[i]
    }
    return { on: on, off: off }
  }
}

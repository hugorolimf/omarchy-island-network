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
import "Enterprise.js" as Enterprise
import "Strings.js" as Strings

// Third layer (see NetState): what the panel does — connect, disconnect,
// forget, the passphrase prompt, DNS and band changes and the clipboard.
NetData {
  id: root

  function cancelPasswordPrompt() {
    passwordSsid = ""
    passwordText = ""
    identityText = ""
    domainText = ""
  }

  function openPasswordPrompt(ssid) {
    if (passwordSsid !== ssid) {
      passwordText = ""
      identityText = ""
      domainText = ""
    }
    passwordSsid = ssid
  }

  // Clipboard writes go through wl-copy's stdin: an argument would show the
  // text to any account that can read process command lines.
  property string clipboardText: ""
  function copyText(text) {
    clipboardText = String(text || "")
    clipboardProc.stdinEnabled = true
    clipboardProc.running = true
  }
  Process {
    id: clipboardProc
    command: ["wl-copy"]
    onStarted: { write(root.clipboardText); stdinEnabled = false; root.clipboardText = "" }
  }

  function copyToClipboard(value) {
    if (!value || !root.bar) return
    copyText(value)
  }

  // Pinning a band reassociates, but the panel deliberately stays open: the
  // reconnect is the thing you want to watch, and the details rows above
  // report it as it happens.
  // scripts/band-pin.sh wraps omarchy-network-band so a band heard a moment
  // ago, but missing from this instant's scan, can still be pinned.
  function setBand(band) {
    if (!band || actionProc.running) return
    root.pendingBand = band
    var script = String(Qt.resolvedUrl("scripts/band-pin.sh")).replace(/^file:\/\//, "")
    actionProc.command = ["sh", script, band]
    actionProc.running = true
  }

  function setDns(provider) {
    if (!root.bar || !provider || actionProc.running) return

    if (provider === "Custom") {
      var launcher = "omarchy-launch-floating-terminal-with-presentation"
      root.bar.run(launcher + " " + Util.shellQuote(root.dnsCommand(provider)))
      root.close()
      return
    }

    root.pendingDnsProvider = provider
    actionProc.command = ["bash", "-c", root.dnsCommand(provider)]
    actionProc.running = true
    root.close()
  }

  function requiresCredentials(security) {
    return Model.requiresCredentials(security, WifiSecurityType.Open, WifiSecurityType.Owe)
  }

  function networkForSsid(ssid) {
    var networks = wifiNetworkObjects || []
    for (var i = 0; i < networks.length; i++) {
      if (networks[i] && networks[i].name === ssid) return networks[i]
    }
    return null
  }

  function wifiIndexForSsid(ssid) {
    for (var i = 0; i < wifiNetworks.length; i++) {
      if (wifiNetworks[i] && wifiNetworks[i].ssid === ssid) return i
    }
    return -1
  }

  function runNetworkAction(kind, network, callback) {
    if (actionKind !== "" || !network) return
    var ssid = network.name || ""
    actionSsid = ssid
    actionKind = kind
    failureSsid = ""
    failureReason = ""
    callback(network)
    // Safety net: if onExited never fires (process death, signal handler
    // throws, etc.), clear the busy state so the row doesn't get stuck on
    // "Connecting…" / "Disconnecting…" forever.
    actionTimeout.restart()
  }

  function clearNetworkAction() {
    actionTimeout.stop()
    if (actionKind === "connect") passwordSsid = ""
    failureSsid = ""
    failureReason = ""
    actionSsid = ""
    actionKind = ""
    refresh()
  }

  function failNetworkAction(network, reason) {
    if (!network || actionKind === "" || actionSsid !== (network.name || "")) return
    actionTimeout.stop()
    failureSsid = actionSsid
    failureReason = networkFailureReason(reason, requiresCredentials(network.security))
    actionSsid = ""
    actionKind = ""
    refresh()
  }

  function networkFailureReason(reason, needsCredentials) {
    return Model.networkFailureReason(reason, needsCredentials, connectionFailReasons)
  }

  function shouldRepromptPassphrase(reason, needsCredentials) {
    return Model.shouldRepromptPassphrase(reason, needsCredentials, connectionFailReasons)
  }

  function checkActionCompletion(network) {
    if (!network || actionKind === "" || actionSsid !== (network.name || "")) return
    if (actionKind === "connect" && network.connected) clearNetworkAction()
    else if (actionKind === "disconnect" && !network.connected && !network.stateChanging) clearNetworkAction()
    else if (actionKind === "forget" && !network.known && !network.stateChanging) clearNetworkAction()
  }

  function connectDirectly(ssid) {
    runNetworkAction("connect", networkForSsid(ssid), function(network) { network.connect() })
  }

  // Every saved network is checked before it reconnects, whatever security
  // its access point advertises: a saved 802.1X profile that does not
  // authenticate the server is never started from here (see Model).
  function connectSaved(net) {
    if (actionKind !== "" || enterpriseCheck.running) return
    unverifiedSsid = ""
    unverifiedUuid = ""
    enterpriseCheck.ssid = net.ssid
    enterpriseCheck.peap = net.security === WifiSecurityType.Wpa2Eap || net.security === WifiSecurityType.WpaEap
    enterpriseCheck.command = ["bash", "-c", Enterprise.enterpriseProfileCheckScript, "nmcli-eap-check", net.ssid]
    enterpriseCheck.running = true
  }

  // Fails closed. Exit 1 on a WPA/WPA2-Enterprise network with exactly one
  // such profile asks for the server, and connecting from there replaces that
  // profile (by UUID) with one that checks it. With several, the panel cannot
  // tell which one the user means and replaces none. Elsewhere
  // (WPA3-Enterprise, dynamic WEP, LEAP) the panel cannot rebuild that
  // profile, and with exit 2 the profiles could not be read: the row says why
  // and nothing connects.
  Process {
    id: enterpriseCheck
    property string ssid: ""
    property bool peap: false
    // Output and exit can land in either order: the second one decides.
    property string found: ""
    property bool outputRead: false
    property int code: -1
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        enterpriseCheck.found = Enterprise.singleUnverifiedProfile(text)
        enterpriseCheck.outputRead = true
        if (enterpriseCheck.code >= 0) enterpriseCheck.decide(enterpriseCheck.code)
      }
    }
    onStarted: { found = ""; outputRead = false; code = -1 }
    onExited: function(exitCode) {
      code = exitCode
      if (outputRead) decide(exitCode)
    }
    function decide(exitCode) {
      if (exitCode === 0) {
        root.connectDirectly(ssid)
        return
      }
      if (exitCode === 1 && peap && found !== "") {
        root.unverifiedSsid = ssid
        root.unverifiedUuid = found
        root.openPasswordPrompt(ssid)
        return
      }
      root.failureSsid = ssid
      if (exitCode === 1 && peap) root.failureReason = Strings.T("Mais de um perfil salvo não confere o servidor")
      else root.failureReason = Strings.T(exitCode === 1 ? "O perfil salvo não confere o servidor" : "Não foi possível conferir o perfil salvo")
    }
  }

  function connectWithPassphrase(ssid, passphrase) {
    runNetworkAction("connect", networkForSsid(ssid), function(network) { network.connectWithPsk(passphrase) })
  }

  // Replaces only the profile the check named for this SSID, if any.
  function connectEnterprise(ssid, identity, domain, passphrase) {
    var replaces = unverifiedSsid === ssid ? unverifiedUuid : ""
    runNetworkAction("connect", networkForSsid(ssid), function(network) {
      enterpriseConnect.secret = passphrase
      enterpriseConnect.command = ["bash", "-c", Enterprise.enterpriseConnectScript, "nmcli-eap", ssid, identity, domain, replaces]
      enterpriseConnect.running = true
    })
  }

  // Creates and activates the 802.1X profile (see Enterprise.enterpriseConnectScript).
  // The password goes over stdin, never argv.
  Process {
    id: enterpriseConnect
    property string secret: ""
    stdinEnabled: true
    onStarted: {
      write(secret + "\n")
      secret = ""
    }
  }

  function disconnect(network) {
    runNetworkAction("disconnect", network || connectedWifiNetwork, function(net) { net.disconnect() })
  }

  // Disconnect from a row's SSID. Rows are primitive snapshots that can outlive
  // their WifiNetwork, and disconnect()'s null fallback targets whatever is
  // connected now, so a stale row must do nothing rather than hit an unrelated
  // network. Callers that mean "drop the current connection" call disconnect().
  function disconnectRow(ssid) {
    var network = networkForSsid(ssid)
    if (network) disconnect(network)
  }

  function forget(net) {
    runNetworkAction("forget", net ? networkForSsid(net.ssid) : null, function(network) { network.forget() })
  }

  // Action runner for DNS provider changes and band pins. Wi-Fi actions use
  // the Quickshell.Networking NetworkManager backend directly.
  Process {
    id: actionProc
    stdout: StdioCollector { waitForEnd: true }
    stderr: StdioCollector { waitForEnd: true }
    onExited: function(exitCode) {
      if (root.pendingDnsProvider !== "") {
        if (exitCode === 0) root.dnsProvider = root.pendingDnsProvider
        root.pendingDnsProvider = ""
      }
      if (root.pendingBand !== "") {
        // A refused or reverted pin leaves bandSelected alone, so the pills
        // keep showing what is actually in force rather than what was asked.
        if (exitCode === 0) root.bandSelected = root.pendingBand
        root.pendingBand = ""
        // The panel stayed open through the reconnect, so pull fresh state now
        // instead of leaving stale readings until the next poll tick.
        root.refresh()
      }
    }
  }

  Timer {
    id: actionTimeout
    // Must outlast NetworkManager's 25s supplicant timeout: a wrong saved
    // PSK fails with WifiAuthTimeout at ~25s, and that failure has to land
    // while the action is still tracked to show "Wrong password" and reopen
    // the passphrase prompt.
    interval: 30000
    repeat: false
    onTriggered: {
      if (!root.actionKind) return
      var reason
      if (root.actionKind === "connect") reason = Strings.T("Tempo esgotado ao conectar")
      else if (root.actionKind === "disconnect") reason = Strings.T("Tempo esgotado ao desconectar")
      else reason = Strings.T("Tempo esgotado ao esquecer")
      root.failureSsid = root.actionSsid
      root.failureReason = reason
      root.actionSsid = ""
      root.actionKind = ""
      root.refresh()
    }
  }
}

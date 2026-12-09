import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import "Model.js" as Model
import "Enterprise.js" as Enterprise
import "Strings.js" as Strings

// Fourth layer (see NetState): what the panel does to Wi-Fi networks —
// connect, disconnect, forget, the passphrase prompt, and the 802.1X checks
// around reconnecting a saved enterprise profile (Enterprise.js).
NetNetworks {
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

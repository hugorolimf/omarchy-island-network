import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import "../io.github.hugorolimf.kit/ui"
import qs.Commons

// Fifth layer (see NetState): the settings the panel changes — DNS
// provider, band pin, Wi-Fi power save, the radio itself — the clipboard,
// and the share/speed-test cards. Setting changes run one at a time in
// `actionProc`; nothing here runs unless the user asked for it.
NetActions {
  id: root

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

  // Pinning a band reassociates, and the panel stays open: the reconnect is
  // the thing to watch. scripts/band-pin.sh wraps omarchy-network-band so a
  // band heard a moment ago, but missing from this instant's scan, can still
  // be pinned.
  function setBand(band) {
    if (!band || actionProc.running) return
    pendingBand = band
    actionProc.command = ["sh", scriptPath("band-pin.sh"), band]
    actionProc.running = true
  }

  // Switching Automatic off has to commit to something, so it pins the band
  // the radio already landed on.
  function toggleBandAuto() {
    if (bandSelected !== "auto") {
      setBand("auto")
      return
    }
    if (bandCurrent === "") return
    setBand(bandCurrent)
  }

  // Power save of the active profile, only when the switch is clicked
  // (scripts/power-save.sh). Off trims the wake-up delay iwlwifi adds.
  function togglePowerSave() {
    if (!canTogglePowerSave || actionProc.running) return
    pendingPowerSave = powerSaveState === "on" ? "off" : "on"
    actionProc.command = ["sh", scriptPath("power-save.sh"), wifiInterface, profileUuid, pendingPowerSave]
    actionProc.running = true
  }

  function setDns(provider) {
    if (!root.bar || !provider || actionProc.running) return

    if (provider === "Custom") {
      var launcher = "omarchy-launch-floating-terminal-with-presentation"
      root.bar.run(launcher + " " + Util.shellQuote(dnsCommand(provider)))
      root.close()
      return
    }

    pendingDnsProvider = provider
    actionProc.command = ["bash", "-c", dnsCommand(provider)]
    actionProc.running = true
    root.close()
  }

  function dnsCommand(provider) {
    var command = "omarchy-dns"
    if (provider) command += " " + Util.shellQuote(provider)
    return command
  }

  function toggleNetwork() {
    if (!networkManagerAvailable) return
    Networking.wifiEnabled = !Networking.wifiEnabled
    Qt.callLater(function() { root.refresh(true) })
  }

  // The share card is its own panel plugin (omarchy.wifiqr) so a replacement
  // design can take it over; summon() routes to whichever implementation is
  // enabled. The panel's own button pins the interface it is showing. The
  // IPC route forces self-detection instead: reads stop while the panel is
  // closed, so its cached interface can be stale.
  function summonWifiQr(forceDetect) {
    controller.hide()
    cancelPasswordPrompt()
    var payload = {}
    if (!forceDetect && info.type === "wifi" && info.iface) {
      payload.iface = info.iface
      if (info.ssid) payload.ssid = info.ssid
    }
    bar.shell.summon("omarchy.wifiqr", JSON.stringify(payload))
  }

  // The speed test is its own panel plugin (omarchy.speedtest); the payload
  // names the connection when this panel knows it.
  function summonSpeedTest() {
    controller.hide()
    cancelPasswordPrompt()
    var connection = ""
    if (info.type === "wifi") connection = info.ssid || "Wi-Fi"
    else if (info.type === "ethernet") connection = "Ethernet"
    bar.shell.summon("omarchy.speedtest", connection ? JSON.stringify({ connection: connection }) : "{}")
  }

  Process {
    id: actionProc
    stdout: StdioCollector { waitForEnd: true }
    stderr: StdioCollector { waitForEnd: true }
    onExited: function(exitCode) {
      if (root.pendingDnsProvider !== "") {
        if (exitCode === 0) root.dnsProvider = root.pendingDnsProvider
        root.pendingDnsProvider = ""
      }
      // A refused or reverted change leaves the setting alone, so the
      // switches show what is in force rather than what was asked.
      if (root.pendingBand !== "") {
        if (exitCode === 0) root.bandSelected = root.pendingBand
        root.pendingBand = ""
      }
      if (root.pendingPowerSave !== "") {
        if (exitCode === 0) {
          // Holds the new state until the next read confirms it, so the
          // switch doesn't flick back for a frame.
          var link = Object.assign({}, root.wifiLink)
          link.powerSave = root.pendingPowerSave
          root.wifiLink = link
        } else {
          console.warn(root.moduleName + ": changing Wi-Fi power save failed (" + exitCode + ")")
        }
        root.pendingPowerSave = ""
      }
      // The panel stayed open through the reconnect: read fresh state now.
      root.refresh()
    }
  }
}

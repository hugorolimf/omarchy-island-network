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

// Fourth layer (see NetState): the keyboard cursor and the header actions it
// fires (Wi-Fi switch, QR code, speed test). Single cursor model:
// exactly one highlighted spot across the whole panel, located via
// `focusSection` + (`headerIndex` | `dnsIndex` | `selectedIndex`). Mouse hover
// and keyboard nav both mutate this state at the root; items never read
// containsMouse for visuals. See CursorSurface for the shared chrome shared by
// rows and pills.
NetActions {
  id: root

  onHeaderActionCountChanged: clampHeaderIndex()

  // Availability shifts as scans land, so the option list can shrink out from
  // under the cursor. Clamp the index and evacuate the section before it
  // disappears, or the panel is left highlighting nothing.
  onBandAvailableChanged: {
    if (bandIndex > bandAvailable.length - 1) bandIndex = Math.max(0, bandAvailable.length - 1)
  }

  onCanSelectBandChanged: {
    if (!canSelectBand && focusSection === "band") {
      focusSection = "dns"
      bandAutoFocused = true
    }
  }

  // Collapsing the pills out from under the cursor would leave it pointing at
  // nothing, so send it up to the switch that is still on screen.
  onBandPillsVisibleChanged: {
    if (!bandPillsVisible) bandAutoFocused = true
  }

  // Keep selectedIndex valid as scans refresh the network list.
  // If the list empties (station gone, e.g. wifi off), bounce the cursor
  // back to the DNS row so the panel doesn't end up with no cursor at all.
  onWifiNetworksChanged: {
    if (wifiNetworks.length === 0) {
      selectedIndex = -1
      wifiActionFocused = false
      if (focusSection === "wifi") focusSection = "dns"
    } else if (passwordSsid !== "") {
      var passwordIndex = wifiIndexForSsid(passwordSsid)
      if (passwordIndex >= 0) {
        selectedIndex = passwordIndex
        focusSection = "wifi"
      }
    } else if (selectedIndex >= wifiNetworks.length) {
      selectedIndex = wifiNetworks.length - 1
    } else if (selectedIndex < 0 && opened) {
      selectedIndex = 0
    }

    if (selectedIndex < 0 || selectedIndex >= wifiNetworks.length || !canForgetNetwork(wifiNetworks[selectedIndex])) {
      wifiActionFocused = false
    }
  }

  function clampHeaderIndex() {
    var max = Math.max(0, headerActionCount - 1)
    if (headerIndex > max) headerIndex = max
    if (headerIndex < 0) headerIndex = 0
  }

  function selectHeaderByDelta(delta) {
    headerIndex = Math.max(0, Math.min(headerActionCount - 1, headerIndex + delta))
  }

  function activateHeader() {
    if (headerIndex === qrHeaderIndex) summonWifiQr()
    else if (headerIndex === speedHeaderIndex) summonSpeedTest()
    else if (headerIndex === toggleHeaderIndex) toggleNetwork()
  }

  function toggleNetwork() {
    if (!networkManagerAvailable) return
    Networking.wifiEnabled = !Networking.wifiEnabled
    Qt.callLater(function() { root.refresh(true) })
  }

  // The share card is its own panel plugin (omarchy.wifiqr) so a replacement
  // design can take it over; summon() routes to whichever implementation is
  // enabled. The panel's own button pins the interface it is showing. The
  // IPC route forces self-detection instead: details polling stops while the
  // panel is closed, so its cached interface can be stale.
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

  // The speed test is its own panel plugin (omarchy.speedtest) so a
  // replacement design can take it over; summon() routes to whichever
  // implementation is enabled. The payload names the connection when this
  // panel knows it; the plugin looks it up itself otherwise.
  function summonSpeedTest() {
    controller.hide()
    cancelPasswordPrompt()
    var connection = ""
    if (info.type === "wifi") connection = info.ssid || "Wi-Fi"
    else if (info.type === "ethernet") connection = "Ethernet"
    bar.shell.summon("omarchy.speedtest", connection ? JSON.stringify({ connection: connection }) : "{}")
  }

  function setHeaderCursor(index) {
    cursorActive = true
    focusSection = "header"
    headerIndex = index
  }

  function selectDnsByDelta(delta) {
    dnsIndex = Math.max(0, Math.min(dnsProviders.length - 1, dnsIndex + delta))
  }

  function activateDns() {
    if (dnsIndex < 0 || dnsIndex >= dnsProviders.length) return
    setDns(dnsProviders[dnsIndex])
  }

  function selectBandByDelta(delta) {
    bandIndex = Math.max(0, Math.min(bandAvailable.length - 1, bandIndex + delta))
  }

  function activateBand() {
    if (bandAutoFocused) {
      toggleBandAuto()
      return
    }
    if (bandIndex < 0 || bandIndex >= bandAvailable.length) return
    setBand(bandAvailable[bandIndex])
  }

  // Switching Automatic off has to commit to something, so it pins whatever
  // band the radio already landed on -- the reading the pills are showing.
  function toggleBandAuto() {
    if (bandSelected !== "auto") {
      setBand("auto")
      return
    }
    if (bandCurrent === "") return
    setBand(bandCurrent)
  }

  // Park the cursor on the pinned band, so opening the panel highlights the
  // pill the user would expect. Under Automatic there are no pills, so the
  // cursor belongs on the switch.
  function syncBandIndex() {
    var idx = bandAvailable.indexOf(bandSelected)
    bandIndex = idx >= 0 ? idx : 0
    bandAutoFocused = !bandPillsVisible
  }

  function bandLabel(band) { return Model.bandLabel(band) }
  function bandTooltip(band) { return Model.bandTooltip(band) }

  function selectByDelta(delta) {
    if (wifiNetworks.length === 0) { selectedIndex = -1; return }
    if (selectedIndex < 0) selectedIndex = delta > 0 ? 0 : wifiNetworks.length - 1
    else selectedIndex = Math.max(0, Math.min(wifiNetworks.length - 1, selectedIndex + delta))
    wifiActionFocused = false
  }

  function canForgetNetwork(net) { return Model.canForgetNetwork(net) }

  function selectWifiActionByDelta(delta) {
    if (selectedIndex < 0 || selectedIndex >= wifiNetworks.length) return
    if (!canForgetNetwork(wifiNetworks[selectedIndex])) {
      wifiActionFocused = false
      return
    }
    if (delta > 0) wifiActionFocused = true
    else if (delta < 0) wifiActionFocused = false
  }

  // Enter/Space on the highlighted row. Mirrors row-click semantics:
  // connected → disconnect, credentials-required/unknown → prompt,
  // passwordless/known → connect.
  function activateSelected() {
    if (busy || selectedIndex < 0 || selectedIndex >= wifiNetworks.length) return
    var net = wifiNetworks[selectedIndex]
    if (!net) return
    if (wifiActionFocused && canForgetNetwork(net)) { forget(net); return }
    // Only act on a row that still resolves. disconnect() falls back to
    // connectedWifiNetwork when handed null, so a row left stale by scan churn
    // would otherwise tear down whatever is connected now instead.
    if (net.connected) { disconnectRow(net.ssid); return }
    if (requiresCredentials(net.security) && !net.known) { openPasswordPrompt(net.ssid); return }
    connectSaved(net)
  }

  // h/j/k/l from the key catcher (NetBody).
  function moveCursor(dx, dy) {
    if (!cursorActive) {
      cursorActive = true
      if (dy >= 0) return
    }
    if (dy !== 0) {
      // Vertical order is header ⇄ band ⇄ DNS ⇄ wifi, with the band section
      // dropping out of the chain entirely when it isn't on screen.
      if (focusSection === "header") {
        if (dy > 0) {
          if (canSelectBand) {
            focusSection = "band"
            bandAutoFocused = true
          } else {
            focusSection = "dns"
          }
        }
      } else if (focusSection === "band") {
        // Automatic on the header line, then the pills -- which collapse
        // away under Automatic, leaving a single row to walk.
        if (dy < 0) {
          if (!bandAutoFocused) {
            bandAutoFocused = true
          } else if (headerActionCount > 0) {
            focusSection = "header"
            headerIndex = 0
          }
        } else if (bandAutoFocused && bandPillsVisible) {
          bandAutoFocused = false
        } else {
          focusSection = "dns"
        }
      } else if (focusSection === "dns") {
        // k from DNS moves up into the band section when it's on screen,
        // then the disconnect button; otherwise stays put. j drops into the
        // wifi list if there's anywhere to land.
        if (dy < 0) {
          if (canSelectBand) {
            focusSection = "band"
            bandAutoFocused = !bandPillsVisible
          } else if (headerActionCount > 0) {
            focusSection = "header"
            headerIndex = 0
          }
        } else if (wifiNetworks.length > 0) {
          focusSection = "wifi"
          if (selectedIndex < 0) selectedIndex = 0
        }
      } else {  // wifi
        // k from the top row escapes back up to the DNS row rather than
        // wrapping around to the bottom of the list.
        if (dy < 0 && selectedIndex <= 0) {
          focusSection = "dns"
          wifiActionFocused = false
        }
        else selectByDelta(dy)
      }
    }
    if (dx !== 0) {
      if (focusSection === "header") selectHeaderByDelta(dx)
      else if (focusSection === "band") { if (!bandAutoFocused) selectBandByDelta(dx) }
      else if (focusSection === "dns") selectDnsByDelta(dx)
      else if (focusSection === "wifi") selectWifiActionByDelta(dx)
    }
  }

  // Enter/Space from the key catcher.
  function activateCursor() {
    if (!cursorActive) return
    if (focusSection === "header") activateHeader()
    else if (focusSection === "band") activateBand()
    else if (focusSection === "dns") activateDns()
    else activateSelected()
  }
}

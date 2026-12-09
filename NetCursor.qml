import QtQuick
import "Model.js" as Model

// Sixth layer (see NetState): the keyboard cursor. One highlighted spot
// across the panel, located by `focusSection` and that section's index.
// Mouse hover and keyboard both move it here; items never read
// containsMouse for visuals (see CursorSurface). Top to bottom the sections
// are header (QR, speed test, Wi-Fi switch) ⇄ card (details, power save) ⇄
// band ⇄ DNS ⇄ Wi-Fi rows, each skipped while it isn't on screen.
NetSettings {
  id: root

  onHeaderActionCountChanged: clampHeaderIndex()

  // Scans can shrink the band list under the cursor.
  onBandAvailableChanged: {
    if (bandIndex > bandAvailable.length - 1) bandIndex = Math.max(0, bandAvailable.length - 1)
  }

  onCanSelectBandChanged: {
    if (!canSelectBand && (focusSection === "band" || focusSection === "card")) {
      focusSection = "dns"
      bandAutoFocused = true
      cardIndex = 0
    }
  }

  // Collapsing the pills under the cursor: up to the switch still on screen.
  onBandPillsVisibleChanged: if (!bandPillsVisible) bandAutoFocused = true
  onDetailsOpenChanged: if (!detailsOpen) cardIndex = 0
  onCanTogglePowerSaveChanged: if (!canTogglePowerSave) cardIndex = 0

  // Keep selectedIndex valid as scans refresh the list. An empty list (Wi-Fi
  // off) sends the cursor to the DNS row so the panel never loses it.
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

    if (selectedIndex < 0 || selectedIndex >= wifiNetworks.length || !canForgetNetwork(wifiNetworks[selectedIndex]))
      wifiActionFocused = false
  }

  function clampHeaderIndex() {
    headerIndex = Math.max(0, Math.min(headerActionCount - 1, headerIndex))
  }

  function setHeaderCursor(index) {
    cursorActive = true
    focusSection = "header"
    headerIndex = index
  }

  function setCardCursor(index) {
    cursorActive = true
    focusSection = "card"
    cardIndex = index
  }

  function activateHeader() {
    if (headerIndex === qrHeaderIndex) summonWifiQr()
    else if (headerIndex === speedHeaderIndex) summonSpeedTest()
    else if (headerIndex === toggleHeaderIndex) toggleNetwork()
  }

  function activateCard() {
    if (cardIndex === 1 && detailsOpen) togglePowerSave()
    else detailsOpen = !detailsOpen
  }

  function activateBand() {
    if (bandAutoFocused) {
      toggleBandAuto()
      return
    }
    if (bandIndex >= 0 && bandIndex < bandAvailable.length) setBand(bandAvailable[bandIndex])
  }

  function activateDns() {
    if (dnsIndex >= 0 && dnsIndex < dnsProviders.length) setDns(dnsProviders[dnsIndex])
  }

  // Park the cursor on the pinned band, so opening the panel highlights the
  // pill the user would expect.
  function syncBandIndex() {
    var idx = bandAvailable.indexOf(bandSelected)
    bandIndex = idx >= 0 ? idx : 0
    bandAutoFocused = !bandPillsVisible
  }

  function bandLabel(band) { return Model.bandLabel(band) }
  function bandTooltip(band) { return Model.bandTooltip(band) }
  function canForgetNetwork(net) { return Model.canForgetNetwork(net) }

  function selectByDelta(delta) {
    if (wifiNetworks.length === 0) { selectedIndex = -1; return }
    if (selectedIndex < 0) selectedIndex = delta > 0 ? 0 : wifiNetworks.length - 1
    else selectedIndex = Math.max(0, Math.min(wifiNetworks.length - 1, selectedIndex + delta))
    wifiActionFocused = false
  }

  function selectWifiActionByDelta(delta) {
    if (selectedIndex < 0 || selectedIndex >= wifiNetworks.length) return
    if (!canForgetNetwork(wifiNetworks[selectedIndex])) {
      wifiActionFocused = false
      return
    }
    if (delta > 0) wifiActionFocused = true
    else if (delta < 0) wifiActionFocused = false
  }

  // Enter/Space on the highlighted row. Mirrors a click: connected →
  // disconnect, credentials needed and unknown → prompt, otherwise connect.
  function activateSelected() {
    if (busy || selectedIndex < 0 || selectedIndex >= wifiNetworks.length) return
    var net = wifiNetworks[selectedIndex]
    if (!net) return
    if (wifiActionFocused && canForgetNetwork(net)) { forget(net); return }
    // Only act on a row that still resolves: disconnect() falls back to
    // whatever is connected now when handed null.
    if (net.connected) { disconnectRow(net.ssid); return }
    if (requiresCredentials(net.security) && !net.known) { openPasswordPrompt(net.ssid); return }
    connectSaved(net)
  }

  function sectionOrder() {
    var list = []
    if (headerActionCount > 0) list.push("header")
    if (canSelectBand) list.push("card", "band")
    list.push("dns")
    if (wifiNetworks.length > 0) list.push("wifi")
    return list
  }

  // A vertical step inside the current section; false at its edge.
  function stepWithin(dy) {
    if (focusSection === "card") {
      if (dy > 0 && cardIndex === 0 && detailsOpen && canTogglePowerSave) { cardIndex = 1; return true }
      if (dy < 0 && cardIndex === 1) { cardIndex = 0; return true }
    } else if (focusSection === "band") {
      if (dy > 0 && bandAutoFocused && bandPillsVisible) { bandAutoFocused = false; return true }
      if (dy < 0 && !bandAutoFocused) { bandAutoFocused = true; return true }
    } else if (focusSection === "wifi") {
      if (dy > 0 && selectedIndex < wifiNetworks.length - 1) { selectByDelta(1); return true }
      if (dy < 0 && selectedIndex > 0) { selectByDelta(-1); return true }
    }
    return false
  }

  // Lands on the nearest row of `section`: its first coming down, its last
  // coming up.
  function enterSection(section, down) {
    if (focusSection === "wifi") wifiActionFocused = false
    focusSection = section
    if (section === "header") headerIndex = 0
    else if (section === "card") cardIndex = !down && detailsOpen && canTogglePowerSave ? 1 : 0
    else if (section === "band") bandAutoFocused = down || !bandPillsVisible
    else if (section === "wifi") {
      if (selectedIndex < 0) selectedIndex = 0
      wifiActionFocused = false
    }
  }

  // h/j/k/l from the key catcher (NetBody). The first press only shows the
  // cursor where it is.
  function moveCursor(dx, dy) {
    if (!cursorActive) {
      cursorActive = true
      if (dy >= 0) return
    }
    if (dy !== 0 && !stepWithin(dy)) {
      var order = sectionOrder()
      var at = order.indexOf(focusSection)
      var next = at < 0 ? order.indexOf("dns") : at + (dy > 0 ? 1 : -1)
      if (next >= 0 && next < order.length && order[next] !== focusSection) enterSection(order[next], dy > 0)
    }
    if (dx !== 0) {
      if (focusSection === "header") headerIndex = Math.max(0, Math.min(headerActionCount - 1, headerIndex + dx))
      else if (focusSection === "band") { if (!bandAutoFocused) bandIndex = Math.max(0, Math.min(bandAvailable.length - 1, bandIndex + dx)) }
      else if (focusSection === "dns") dnsIndex = Math.max(0, Math.min(dnsProviders.length - 1, dnsIndex + dx))
      else if (focusSection === "wifi") selectWifiActionByDelta(dx)
    }
  }

  // Enter/Space from the key catcher.
  function activateCursor() {
    if (!cursorActive) return
    if (focusSection === "header") activateHeader()
    else if (focusSection === "card") activateCard()
    else if (focusSection === "band") activateBand()
    else if (focusSection === "dns") activateDns()
    else activateSelected()
  }
}

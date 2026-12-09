import QtQuick
import "../io.github.hugorolimf.kit/ui"
import qs.Commons

// The popup's content, built by Panel.qml's Loader only while the popup is on
// screen. Catches all unhandled keys for keyboard navigation. AfterItem
// priority lets the passphrase TextField (a child via focus chain) get its
// keys first; only events the focused subtree ignores bubble back here.
PanelKeyCatcher {
  id: bodyRoot
  // The panel (Panel.qml): state, actions and cursor.
  property var panel

  readonly property real contentHeightHint: column.implicitHeight

  // Freeze the cursor model while the inline password prompt or the row
  // menu holds the keys.
  blocked: panel.passwordSsid !== "" || rowMenu.opened

  onMoveRequested: function(dx, dy) { panel.moveCursor(dx, dy) }
  onActivateRequested: panel.activateCursor()
  onCloseRequested: panel.close()
  onTabRequested: function(direction) { panel.switchPanel(direction) }
  onTextKey: function(t) {
    if (t === "r" || t === "R") panel.refresh(true)
    else if (t === "w" || t === "W") panel.toggleNetwork()
  }

  Column {
    id: column
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    spacing: Style.space(12)

    // Network icon · name + what the link is · actions.
    NetHero {
      width: parent.width
      panel: bodyRoot.panel
    }

    // Wi-Fi on or off, said in words, with what it means right now.
    NetWifiSwitch {
      width: parent.width
      panel: bodyRoot.panel
    }

    // Traffic, ping, IP and gateway.
    NetDetails {
      width: parent.width
      panel: bodyRoot.panel
    }

    // The Wi-Fi link as the card sees it, then the band it may use.
    PanelSeparator {
      visible: panel.canSelectBand
      foreground: panel.bar.foreground
    }

    NetCardSection {
      width: parent.width
      panel: bodyRoot.panel
    }

    NetBandSection {
      width: parent.width
      panel: bodyRoot.panel
    }

    PanelSeparator {
      foreground: panel.bar.foreground
    }

    NetDnsSection {
      width: parent.width
      panel: bodyRoot.panel
    }

    // Wi-Fi networks (only if there is a Wi-Fi card).
    PanelSeparator {
      visible: panel.wifiStationAvailable
      foreground: panel.bar.foreground
    }

    NetListHeader {
      width: parent.width
      panel: bodyRoot.panel
    }

    NetList {
      width: parent.width
      panel: bodyRoot.panel
      onMenuRequested: function(net, source, x, y) {
        var p = source.mapToItem(bodyRoot, x, y)
        rowMenu.show(net, p.x, p.y)
      }
    }
  }

  // Right-click menu of a network row (connect, disconnect, forget).
  NetRowMenu {
    id: rowMenu
    panel: bodyRoot.panel
    onClosed: bodyRoot.forceActiveFocus()
  }
}

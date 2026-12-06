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

// The popup's content, built by Panel.qml's Loader only while the popup is on
// screen. Catches all unhandled keys for keyboard navigation. AfterItem
// priority lets the passphrase TextField (a child via focus chain) get its
// keys first; only events the focused subtree ignores bubble back here.
PanelKeyCatcher {
  id: bodyRoot
  // The panel (Panel.qml): state, actions and cursor.
  property var panel

  readonly property real contentHeightHint: column.implicitHeight
  // The connection phrase swap (outside the Loader) fades this line.
  readonly property Item heroMetaItem: hero.metaItem

  // Freeze the cursor model while the inline password prompt is open;
  // the TextField inside owns input until Esc/Enter/Cancel.
  // The row menu holds the keys too while it is open.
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

    // Hero: network icon · SSID + state · actions
    NetHero {
      id: hero
      width: parent.width
      panel: bodyRoot.panel
    }

    // Wi-Fi on or off, said in words, with what it means right now.
    NetWifiSwitch {
      width: parent.width
      panel: bodyRoot.panel
    }

    // Connection details: transfer metrics first, then IP/Gateway.
    NetDetails {
      width: parent.width
      panel: bodyRoot.panel
    }

    // Signal readout and Wi-Fi band selection, on any Wi-Fi link.
    PanelSeparator {
      visible: panel.canSelectBand
      foreground: panel.bar.foreground
    }

    NetBandSection {
      width: parent.width
      panel: bodyRoot.panel
    }

    // DNS provider selection.
    PanelSeparator {
      foreground: panel.bar.foreground
    }

    NetDnsSection {
      width: parent.width
      panel: bodyRoot.panel
    }

    // Wi-Fi networks (only if a Wi-Fi station is available).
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

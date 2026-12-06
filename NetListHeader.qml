import QtQuick
import "../io.github.hugorolimf.kit/ui"
import qs.Commons
import "Strings.js" as Strings

// Line above the Wi-Fi list: what the list is doing, and a button that scans
// for networks again (same as the R key).
Item {
  id: header
  // The panel (Panel.qml): state, actions and cursor.
  property var panel

  visible: panel.wifiStationAvailable
  implicitHeight: Math.max(label.implicitHeight, refreshButton.implicitHeight)

  PanelSectionHeader {
    id: label
    anchors.left: parent.left
    anchors.right: refreshButton.left
    anchors.rightMargin: Style.space(8)
    anchors.verticalCenter: parent.verticalCenter
    text: header.panel.scanning ? Strings.T("PROCURANDO REDES…") : Strings.T("REDES WI-FI")
    foreground: header.panel.bar.foreground
    fontFamily: header.panel.bar.fontFamily
    elide: Text.ElideRight
  }

  Button {
    id: refreshButton
    readonly property int iconPx: Math.round(Style.font.subtitle * 1.1)
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    implicitWidth: iconPx + Style.space(5) * 2 + 2
    implicitHeight: iconPx + Style.space(2) * 2 + 2
    horizontalPadding: Style.space(5)
    verticalPadding: Style.space(2)
    tooltipText: Strings.T("Atualizar lista (R)")
    enabled: !header.panel.scanning
    onClicked: header.panel.refresh(true)

    AnatomyIcon {
      anchors.centerIn: parent
      path: Anatomy.icons.refresh
      size: refreshButton.iconPx
      color: !refreshButton.enabled ? Anatomy.lo : (refreshButton.hot ? Anatomy.strong : Anatomy.hi)
    }
  }
}

import QtQuick
import Quickshell.Networking
import "../io.github.hugorolimf.kit/ui"
import qs.Commons
import "Strings.js" as Strings

// Line above the Wi-Fi list: what the list is doing, and a button that scans
// again (same as the R key). Its arrow turns while a scan runs and stops,
// upright, when the scan answers.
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
    enabled: !header.panel.scanning && Networking.wifiEnabled
    onClicked: header.panel.refresh(true)

    AnatomyIcon {
      id: refreshIcon
      anchors.centerIn: parent
      path: Anatomy.icons.refresh
      size: refreshButton.iconPx
      color: header.panel.scanning ? Anatomy.hi : (!refreshButton.enabled ? Anatomy.lo : (refreshButton.hot ? Anatomy.strong : Anatomy.hi))
    }

    RotationAnimator {
      target: refreshIcon
      from: 0
      to: 360
      duration: 900
      loops: Animation.Infinite
      running: header.panel.scanning && header.visible
      // Back to upright once the scan answers, in one short turn.
      onRunningChanged: if (!running) settle.restart()
    }

    RotationAnimator {
      id: settle
      target: refreshIcon
      to: 360
      duration: header.panel.motionMove
      easing.type: Easing.OutCubic
      onFinished: refreshIcon.rotation = 0
    }
  }
}

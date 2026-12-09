import QtQuick
import Quickshell.Networking
import "../io.github.hugorolimf.kit/ui"
import qs.Commons
import "Strings.js" as Strings

// Line above the Wi-Fi list: what the list is doing, and a button that scans
// again (same as the R key). While a scan or a full read runs, the title
// says so and the arrow turns; once it answers, a quiet "updated just now /
// 30 s ago" sits by the button.
Item {
  id: header
  // The panel (Panel.qml): state, actions and cursor.
  property var panel

  visible: panel.wifiStationAvailable
  implicitHeight: Math.max(label.implicitHeight, refreshButton.implicitHeight)
  readonly property bool working: panel.scanning || panel.fullReading

  // "updated …", recounted every 5 s while the panel shows it.
  property double now: Date.now()
  Timer {
    interval: 5000
    repeat: true
    running: header.visible && header.panel.opened && !header.working && header.panel.updatedAt > 0
    onTriggered: header.now = Date.now()
  }
  readonly property string ago: {
    var at = panel.updatedAt
    if (at <= 0) return ""
    var s = Math.max(0, Math.round((now - at) / 1000))
    if (s < 10) return Strings.T("atualizado agora")
    if (s < 60) return Strings.T("atualizado há %1 s").replace("%1", Math.floor(s / 5) * 5)
    return Strings.T("atualizado há %1 min").replace("%1", Math.floor(s / 60))
  }
  Connections {
    target: header.panel
    function onUpdatedAtChanged() { header.now = Date.now() }
  }

  PanelSectionHeader {
    id: label
    anchors.left: parent.left
    anchors.right: when.left
    anchors.rightMargin: Style.space(8)
    anchors.verticalCenter: refreshButton.verticalCenter
    text: header.panel.scanning ? Strings.T("PROCURANDO REDES…") : (header.panel.fullReading ? Strings.T("ATUALIZANDO…") : Strings.T("REDES WI-FI"))
    foreground: header.panel.bar.foreground
    fontFamily: header.panel.bar.fontFamily
    elide: Text.ElideRight
  }

  Text {
    id: when
    anchors.right: refreshButton.left
    anchors.rightMargin: Style.space(4)
    anchors.verticalCenter: refreshButton.verticalCenter
    text: header.working ? "" : header.ago
    color: Anatomy.lo
    font.family: header.panel.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
    opacity: text === "" ? 0 : 1
    Behavior on opacity { NumberAnimation { duration: 160 } }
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
      color: header.working ? Anatomy.hi : (!refreshButton.enabled ? Anatomy.lo : (refreshButton.hot ? Anatomy.strong : Anatomy.hi))
    }

    RotationAnimator {
      target: refreshIcon
      from: 0
      to: 360
      duration: 900
      loops: Animation.Infinite
      running: header.working && header.visible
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

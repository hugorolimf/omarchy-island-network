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

// Connection details: transfer metrics first, then IP/Gateway.
Column {
  id: details
  // The panel (Panel.qml): state, actions and cursor.
  property var panel

  visible: !!panel.info.iface
  spacing: Style.spacing.labelGap

  GridLayout {
    width: parent.width
    columns: 4
    columnSpacing: Style.space(20)
    rowSpacing: Style.spacing.labelGap

    // Always mounted: these two used to appear a beat after the panel
    // opened, once the first probe returned, shoving everything below
    // them down. They now hold their place and read "--" until there is
    // a sample.
    InfoLabel { text: "Ping" }
    DetailValue {
      panel: details.panel
      text: details.panel.formatPingLatency(details.panel.internetPingLatency)
      color: details.panel.internetPingPacketLoss > 0 ? Anatomy.red : Anatomy.strong
    }
    InfoLabel { text: Strings.T("Perda") }
    DetailValue {
      panel: details.panel
      text: details.panel.formatPacketLoss(details.panel.internetPingPacketLoss)
      color: details.panel.internetPingPacketLoss > 0 ? Anatomy.red : Anatomy.strong
    }

    InfoLabel { text: Strings.T("Recebendo") }
    DetailValue { panel: details.panel; text: details.panel.hasTransferStats ? details.panel.formatRate(details.panel.downloadRate) : "--" }
    InfoLabel { text: Strings.T("Enviando") }
    DetailValue { panel: details.panel; text: details.panel.hasTransferStats ? details.panel.formatRate(details.panel.uploadRate) : "--" }

    InfoLabel { text: Strings.T("Baixado") }
    DetailValue { panel: details.panel; text: details.panel.hasTransferStats ? details.panel.formatBytes(parseFloat(details.panel.info.rx_bytes || "0")) : "--" }
    InfoLabel { text: Strings.T("Enviado") }
    DetailValue { panel: details.panel; text: details.panel.hasTransferStats ? details.panel.formatBytes(parseFloat(details.panel.info.tx_bytes || "0")) : "--" }

    InfoLabel { text: Strings.T("IP") }
    DetailValue {
      panel: details.panel
      text: details.panel.info.ip || "--"
      copyable: !!details.panel.info.ip
      tooltipText: Strings.T("Copiar IP")
    }
    InfoLabel { text: "Gateway" }
    DetailValue {
      panel: details.panel
      text: details.panel.info.gateway || "--"
      copyable: !!details.panel.info.gateway
      tooltipText: Strings.T("Copiar gateway")
    }
  }

  component DetailValue: InfoValue {
    property var panel
    property bool copyable: false
    property string tooltipText: Strings.T("Copiar")

    Layout.fillWidth: true
    horizontalAlignment: Text.AlignRight

    MouseArea {
      id: valueMouse
      anchors.fill: parent
      enabled: copyable && parent.text !== ""
      hoverEnabled: enabled
      cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: parent.panel.copyToClipboard(parent.text)
    }

    PanelToolTip {
      visible: valueMouse.enabled && valueMouse.containsMouse
      text: tooltipText
      fontFamily: Anatomy.sans
    }
  }

  // anatomy .meter .t: muted label, strong mono value.
  component InfoLabel: Text {
    textFormat: Text.PlainText
    color: Anatomy.muted
    font.family: Anatomy.sans
    font.pixelSize: Style.font.bodySmall
  }

  component InfoValue: Text {
    textFormat: Text.PlainText
    color: Anatomy.strong
    font.family: Anatomy.mono
    font.pixelSize: Style.font.bodySmall
    font.weight: Font.Medium
  }
}

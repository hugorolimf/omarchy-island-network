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

// Hero: network icon · SSID + state · actions (QR code, speed test).
Item {
  id: hero
  // The panel (Panel.qml): state, actions and cursor.
  property var panel
  // The state line the panel's connection phrase swap fades.
  readonly property Item metaItem: heroMeta

  implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight, heroActions.implicitHeight)

  // Status only — the switch owns toggling, mouse and keyboard alike.
  Item {
    id: heroIcon
    implicitWidth: Style.font.display
    implicitHeight: Style.font.display
    opacity: hero.panel.networkManagerAvailable ? 1.0 : 0.5
    anchors.left: parent.left
    anchors.verticalCenter: parent.verticalCenter

    AnatomyIcon {
      anchors.fill: parent
      visible: hero.panel.heroPaths.off !== ""
      path: hero.panel.heroPaths.off
      size: Style.font.display
      strokeWidth: 1.3
      color: Anatomy.lo
    }

    AnatomyIcon {
      anchors.fill: parent
      path: hero.panel.heroPaths.on
      size: Style.font.display
      strokeWidth: 1.3
      color: hero.panel.kind === "disconnected" ? Anatomy.mid : Anatomy.hi
    }
  }

  // Sharing belongs to the connected-network hero rather than the scan
  // result row. The radio switch is the Wi-Fi row below the hero.
  RowLayout {
    id: heroActions
    spacing: Style.space(8)
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter

    HeroIconButton {
      id: qrAction
      visible: hero.panel.canShareWifi
      iconPath: Anatomy.icons.qr
      tooltipText: Strings.T("Mostrar QR code")
      hasCursor: hero.panel.qrHeaderHasCursor
      Layout.alignment: Qt.AlignVCenter
      onHovered: function(on) { if (on) hero.panel.setHeaderCursor(hero.panel.qrHeaderIndex) }
      onClicked: hero.panel.summonWifiQr()
    }

    HeroIconButton {
      id: speedAction
      visible: hero.panel.canRunSpeedTest
      iconPath: Anatomy.icons.gauge
      tooltipText: Strings.T("Testar velocidade")
      hasCursor: hero.panel.speedHeaderHasCursor
      Layout.alignment: Qt.AlignVCenter
      onHovered: function(on) { if (on) hero.panel.setHeaderCursor(hero.panel.speedHeaderIndex) }
      onClicked: hero.panel.summonSpeedTest()
    }
  }

  Column {
    id: heroLabels
    anchors.left: heroIcon.right
    anchors.leftMargin: Style.space(14)
    anchors.right: parent.right
    anchors.rightMargin: heroActions.width > 0 ? heroActions.width + Style.space(12) : 0
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.space(2)

    // Link detail rides inline after the name — "Ethernet (2.5gbit)" —
    // rather than in a pill, which crowded the on/off switch.
    Text {
      id: heroSsid
      textFormat: Text.PlainText
      width: parent.width

      readonly property string title: {
        var p = hero.panel
        if (p.info.type === "wifi") return p.info.ssid || "Wi-Fi"
        if (p.info.type === "ethernet") return "Ethernet"
        return p.info.iface || (p.kind === "disconnected" ? Strings.T("Desconectado") : Strings.T("Sem conexão"))
      }
      readonly property string detail: hero.panel.headerDetail()

      text: heroSsid.detail !== "" ? heroSsid.title + " (" + heroSsid.detail + ")" : heroSsid.title
      color: Anatomy.strong
      font.family: Anatomy.sans
      font.pixelSize: Style.font.title
      font.weight: Font.DemiBold
      elide: Text.ElideRight
    }

    Text {
      id: heroMeta
      textFormat: Text.PlainText
      width: parent.width
      text: {
        var p = hero.panel
        if (p.info.type === "wifi") {
          if (p.canDisconnect) return p.connectionPhrase.toUpperCase()
          if (p.kind === "disconnected") return Strings.T("NÃO CONECTADO")
          return ""
        }
        if (p.info.type === "ethernet") return p.connectionPhrase.toUpperCase()
        if (p.kind === "disconnected") return Strings.T("NÃO CONECTADO")
        return ""
      }
      visible: text !== ""
      color: Anatomy.muted
      font.family: Anatomy.mono
      font.pixelSize: Style.font.caption
      font.weight: Font.DemiBold
      font.letterSpacing: Anatomy.labelSpacing
      elide: Text.ElideRight
    }
  }

  // Square hero action (QR code, speed test) drawn as an anatomy stroke icon.
  // Same Button underneath, so hover/cursor/tooltip behave as before.
  component HeroIconButton: Button {
    id: heroButton
    property string iconPath: ""
    readonly property int iconPx: Math.round(Style.font.subtitle * 1.3)

    implicitWidth: iconPx + Style.space(5) * 2 + 2
    implicitHeight: iconPx + Style.space(2) * 2 + 2
    horizontalPadding: Style.space(5)
    verticalPadding: Style.space(2)

    AnatomyIcon {
      anchors.centerIn: parent
      path: heroButton.iconPath
      size: heroButton.iconPx
      color: heroButton.hot ? Anatomy.strong : Anatomy.hi
    }
  }
}

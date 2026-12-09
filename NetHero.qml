import QtQuick
import QtQuick.Layouts
import "../io.github.hugorolimf.kit/ui"
import qs.Commons
import "Model.js" as Model
import "Card.js" as Card
import "Strings.js" as Strings

// Hero: network icon · name + one line of what the link is · actions
// (QR code, speed test). The line says something real (the Wi-Fi standard,
// band, signal) and stays put; it doesn't cycle.
Item {
  id: hero
  // The panel (Panel.qml): state, actions and cursor.
  property var panel

  implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight, heroActions.implicitHeight)

  // Status only: the Wi-Fi switch below owns toggling.
  Item {
    id: heroIcon
    implicitWidth: Style.font.display
    implicitHeight: Style.font.display
    opacity: hero.panel.networkManagerAvailable ? 1.0 : 0.5
    anchors.left: parent.left
    anchors.verticalCenter: parent.verticalCenter

    NetSignalGlyph {
      anchors.fill: parent
      visible: hero.panel.kind === "wifi"
      strength: hero.panel.signalStrength
      size: Style.font.display
      strokeWidth: 1.3
      duration: hero.panel.motionMove
    }

    AnatomyIcon {
      anchors.fill: parent
      visible: hero.panel.kind !== "wifi"
      path: hero.panel.kind === "ethernet"
        ? Anatomy.icons.ethernet
        : Anatomy.icons.wifi1 + Anatomy.icons.wifi2 + Anatomy.icons.wifi3 + Anatomy.icons.wifiDot + Anatomy.icons.slash
      size: Style.font.display
      strokeWidth: 1.3
      color: hero.panel.kind === "disconnected" ? Anatomy.mid : Anatomy.hi
    }
  }

  RowLayout {
    id: heroActions
    spacing: Style.space(8)
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter

    HeroIconButton {
      visible: hero.panel.canShareWifi
      iconPath: Anatomy.icons.qr
      tooltipText: Strings.T("Mostrar QR code")
      hasCursor: hero.panel.qrHeaderHasCursor
      Layout.alignment: Qt.AlignVCenter
      onHovered: function(on) { if (on) hero.panel.setHeaderCursor(hero.panel.qrHeaderIndex) }
      onClicked: hero.panel.summonWifiQr()
    }

    HeroIconButton {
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

    // Link detail rides inline after the name: "Ethernet (2,5 Gbit/s)".
    Text {
      id: heroName
      textFormat: Text.PlainText
      width: parent.width

      readonly property string title: {
        var p = hero.panel
        if (p.info.type === "wifi") return p.info.ssid || (p.connectedWifiNetwork ? p.connectedWifiNetwork.name : "") || "Wi-Fi"
        if (p.info.type === "ethernet" || p.kind === "ethernet") return "Ethernet"
        if (p.kind === "wifi" && p.connectedWifiNetwork) return p.connectedWifiNetwork.name
        return p.kind === "disconnected" ? Strings.T("Desconectado") : Strings.T("Sem conexão")
      }
      readonly property string detail: Model.headerDetail(hero.panel.info)

      text: detail !== "" ? title + " (" + detail + ")" : title
      color: Anatomy.strong
      font.family: Anatomy.sans
      font.pixelSize: Style.font.title
      font.weight: Font.DemiBold
      elide: Text.ElideRight
    }

    Text {
      textFormat: Text.PlainText
      width: parent.width
      text: {
        var p = hero.panel
        if (p.kind === "disconnected") return Strings.T("NÃO CONECTADO")
        if (p.kind === "ethernet") return Strings.T("CONECTADO PELO CABO")
        var link = p.wifiLink
        var parts = []
        var gen = Card.generationName(link.generation || 0)
        if (gen) parts.push(gen)
        if (link.band) parts.push(Model.bandLabel(link.band))
        if (link.dbm !== undefined) parts.push(Card.qualityWord(link.dbm))
        return parts.length > 0 ? parts.join(" · ").toUpperCase() : Strings.T("CONECTADO")
      }
      color: Anatomy.muted
      font.family: Anatomy.mono
      font.pixelSize: Style.font.caption
      font.weight: Font.DemiBold
      font.letterSpacing: Anatomy.labelSpacing
      elide: Text.ElideRight
    }
  }

  // Square hero action (QR code, speed test) drawn as an anatomy stroke icon.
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

import QtQuick
import QtQuick.Layouts
import "../io.github.hugorolimf.kit/ui"
import qs.Commons
import "Card.js" as Card
import "Model.js" as Model
import "Strings.js" as Strings

// The Wi-Fi link as the card reports it (iw + NetworkManager, read by
// scripts/status.sh): one summary line always, the details on demand, and
// the power-save switch among them.
Column {
  id: section
  // The panel (Panel.qml): state, actions and cursor.
  property var panel
  readonly property var link: panel.wifiLink
  readonly property bool hasLink: link.freq !== undefined && link.freq > 0

  visible: panel.canSelectBand
  spacing: Style.space(8)

  Item {
    width: parent.width
    implicitHeight: Math.max(title.implicitHeight, detailsButton.implicitHeight)

    PanelSectionHeader {
      id: title
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      text: Strings.T("CONEXÃO WI-FI")
      foreground: section.panel.bar.foreground
      fontFamily: section.panel.bar.fontFamily
    }

    // Folds the details open or shut; the chevron turns once per click.
    Button {
      id: detailsButton
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      implicitWidth: detailsRow.implicitWidth + Style.space(6) * 2
      implicitHeight: detailsRow.implicitHeight + Style.space(2) * 2
      horizontalPadding: Style.space(6)
      verticalPadding: Style.space(2)
      tooltipText: section.panel.detailsOpen ? Strings.T("Ocultar detalhes") : Strings.T("Mostrar detalhes")
      hasCursor: section.panel.cursorActive && section.panel.focusSection === "card" && section.panel.cardIndex === 0
      onHovered: function(on) { if (on) section.panel.setCardCursor(0) }
      onClicked: section.panel.detailsOpen = !section.panel.detailsOpen

      Row {
        id: detailsRow
        anchors.centerIn: parent
        spacing: Style.space(4)

        Text {
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: Strings.T("DETALHES")
          color: detailsButton.hot ? Anatomy.strong : Anatomy.muted
          font.family: Anatomy.mono
          font.pixelSize: Style.font.caption
          font.weight: Font.DemiBold
          font.letterSpacing: Anatomy.labelSpacing
        }

        AnatomyIcon {
          anchors.verticalCenter: parent.verticalCenter
          path: Anatomy.icons.chevronDown
          size: Style.font.caption + 2
          color: detailsButton.hot ? Anatomy.strong : Anatomy.muted
          rotation: section.panel.detailsOpen ? 180 : 0
          Behavior on rotation { NumberAnimation { duration: section.panel.motionMove; easing.type: Easing.Bezier; easing.bezierCurve: Anatomy.ease } }
        }
      }
    }
  }

  // "Wi-Fi 5 · 5 GHz · canal 44 · 80 MHz"      "−41 dBm · Ótimo"
  Item {
    width: parent.width
    implicitHeight: Math.max(summaryText.implicitHeight, signalText.implicitHeight)

    Text {
      id: summaryText
      anchors.left: parent.left
      anchors.right: signalText.left
      anchors.rightMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: section.hasLink ? Card.summary(section.link) : "--"
      color: Anatomy.text
      font.family: Anatomy.mono
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
    }

    Text {
      id: signalText
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: section.link.dbm !== undefined ? "−" + Math.abs(section.link.dbm) + " dBm · " + Card.qualityWord(section.link.dbm) : ""
      color: section.panel.signalColor(section.link.dbm)
      font.family: Anatomy.mono
      font.pixelSize: Style.font.bodySmall
      font.weight: Font.Medium
      Behavior on color { ColorAnimation { duration: section.panel.motionMove } }
    }
  }

  // The details unfold by height, so the sections below slide instead of
  // jumping; `visible` drops only at a real zero.
  Item {
    width: parent.width
    clip: true
    visible: height > 0
    height: section.panel.detailsOpen ? detailsColumn.implicitHeight : 0
    opacity: section.panel.detailsOpen ? 1 : 0
    Behavior on height { NumberAnimation { duration: section.panel.motionMove; easing.type: Easing.Bezier; easing.bezierCurve: Anatomy.ease } }
    Behavior on opacity { NumberAnimation { duration: section.panel.motionFast; easing.type: Easing.Bezier; easing.bezierCurve: Anatomy.ease } }

    Column {
      id: detailsColumn
      width: parent.width
      spacing: Style.space(8)

      GridLayout {
        width: parent.width
        columns: 4
        columnSpacing: Style.space(20)
        rowSpacing: Style.spacing.labelGap

        CardLabel { text: Strings.T("Padrão") }
        CardValue { text: section.hasLink ? Card.protocolName(section.link.generation) : "--" }
        CardLabel { text: Strings.T("Frequência") }
        CardValue { text: section.hasLink ? section.link.freq + " MHz" : "--" }

        CardLabel { text: Strings.T("Sinal") }
        CardValue {
          text: section.link.dbm !== undefined
            ? "−" + Math.abs(section.link.dbm) + " dBm" + (section.panel.signalStrength >= 0 ? " · " + section.panel.signalStrength + "%" : "")
            : "--"
        }
        CardLabel { text: Strings.T("Potência") }
        CardValue { text: section.link.txpower ? section.link.txpower + " dBm" : "--" }

        CardLabel { text: "MCS" }
        CardValue { text: Card.mcsText(section.link.rx).replace(/^MCS /, "") }
        CardLabel { text: Strings.T("Taxa") }
        CardValue {
          text: section.link.rx
            ? "↓" + Math.round(section.link.rx.mbps) + " ↑" + (section.link.tx ? Math.round(section.link.tx.mbps) : 0) + " Mbit/s"
            : "--"
        }

        CardLabel { text: Strings.T("Placa") }
        CardValue {
          text: section.panel.cardBands.length > 0
            ? section.panel.cardBands.map(function(b) { return Model.decimal(b) }).join(" · ") + " GHz"
            : "--"
        }
        CardLabel { text: "Wi-Fi" }
        CardValue { text: Card.generationName(section.link.generation || 0) || "--" }
      }

      NetPowerSaveRow {
        width: parent.width
        panel: section.panel
      }
    }
  }

  // anatomy .meter .t: muted label, strong mono value (as NetDetails).
  component CardLabel: Text {
    textFormat: Text.PlainText
    color: Anatomy.muted
    font.family: Anatomy.sans
    font.pixelSize: Style.font.bodySmall
  }

  component CardValue: Text {
    Layout.fillWidth: true
    horizontalAlignment: Text.AlignRight
    textFormat: Text.PlainText
    color: Anatomy.strong
    font.family: Anatomy.mono
    font.pixelSize: Style.font.bodySmall
    font.weight: Font.Medium
    elide: Text.ElideRight
  }
}

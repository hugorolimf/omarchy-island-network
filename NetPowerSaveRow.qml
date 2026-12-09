import QtQuick
import "../io.github.hugorolimf.kit/ui"
import qs.Commons
import "Strings.js" as Strings

// Wi-Fi power save of the active connection: what the card is doing now,
// and a switch that changes the saved profile. Only a click changes it.
Item {
  id: row
  // The panel (Panel.qml): state, actions and cursor.
  property var panel
  readonly property bool on: panel.powerSaveState === "on"
  readonly property bool known: panel.powerSaveState !== ""

  implicitHeight: Math.max(labels.implicitHeight, toggle.implicitHeight)
  opacity: panel.canTogglePowerSave ? 1 : 0.5

  Column {
    id: labels
    anchors.left: parent.left
    anchors.right: toggle.left
    anchors.rightMargin: Style.space(10)
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.space(1)

    Text {
      width: parent.width
      textFormat: Text.PlainText
      text: Strings.T("Economia de energia")
      color: Anatomy.text
      font.family: Anatomy.sans
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
    }

    Text {
      width: parent.width
      textFormat: Text.PlainText
      text: !row.known ? "--"
        : row.panel.pendingPowerSave !== "" ? Strings.T("Aplicando…")
        : row.on ? Strings.T("Ligada: poupa bateria, com mais atraso")
        : Strings.T("Desligada: menos atraso")
      color: Anatomy.muted
      font.family: Anatomy.mono
      font.pixelSize: Style.font.caption
      elide: Text.ElideRight
    }
  }

  ToggleSwitch {
    id: toggle
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    trackHeight: Math.round(Style.font.caption * 1.3)
    cursorPad: Style.space(3)
    checked: row.on
    busy: row.panel.pendingPowerSave !== "" || !row.panel.canTogglePowerSave
    hasCursor: row.panel.cursorActive && row.panel.focusSection === "card" && row.panel.cardIndex === 1
    foreground: row.panel.bar.foreground
    onToggled: row.panel.togglePowerSave()
    onHovered: function(isHovered) { if (isHovered) row.panel.setCardCursor(1) }

    PanelToolTip {
      visible: toggle.containsMouse
      text: row.on
        ? Strings.T("Desligar: menos atraso, um pouco mais de bateria. Pode reconectar por um instante.")
        : Strings.T("Ligar: poupa bateria, com mais atraso. Pode reconectar por um instante.")
      fontFamily: Anatomy.sans
    }
  }
}

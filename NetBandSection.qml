import QtQuick
import "../io.github.hugorolimf.kit/ui"
import qs.Commons
import "Strings.js" as Strings

// Wi-Fi band selection: the Automatic switch on the header line, then one
// pill per band this network answers on and the card can use, each with the
// signal it arrives at.
Column {
  id: section
  // The panel (Panel.qml): state, actions and cursor.
  property var panel

  visible: panel.canSelectBand
  spacing: Style.space(10)

  // "Automatic" rides on the header line rather than under the pills: it
  // qualifies the whole row, and at header scale it reads as a modifier
  // instead of competing with the band choices for attention.
  Item {
    width: parent.width
    implicitHeight: Math.max(bandHeader.implicitHeight, bandAutoRow.implicitHeight)

    PanelSectionHeader {
      id: bandHeader
      text: section.panel.bandSectionTitle
      foreground: section.panel.bar.foreground
      fontFamily: section.panel.bar.fontFamily
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
    }

    Row {
      id: bandAutoRow
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(6)

      PanelSectionHeader {
        id: bandAutoLabel
        text: Strings.T("AUTOMÁTICO")
        foreground: section.panel.bar.foreground
        fontFamily: section.panel.bar.fontFamily
        anchors.verticalCenter: parent.verticalCenter
      }

      // Sized off the label rather than the theme's control height so it
      // reads as part of the header, and centred on the label's *glyphs*:
      // PanelSectionHeader carries topPadding to protect Nerd Font
      // overshoot, which pushes its text below its own box centre, so a
      // plain verticalCenter would sit the switch visibly high.
      ToggleSwitch {
        id: bandAutoSwitch
        trackHeight: Math.round(bandAutoLabel.font.pixelSize * 1.2)
        cursorPad: Style.space(3)
        anchors.verticalCenter: bandAutoLabel.verticalCenter
        anchors.verticalCenterOffset: Math.round(bandAutoLabel.topPadding / 2)
        checked: !section.panel.bandPinned
        busy: section.panel.bandBusy
        hasCursor: section.panel.cursorActive && section.panel.focusSection === "band" && section.panel.bandAutoFocused
        foreground: section.panel.bar.foreground
        onToggled: section.panel.toggleBandAuto()

        onHovered: function(isHovered) {
          if (!isHovered) return
          section.panel.cursorActive = true
          section.panel.focusSection = "band"
          section.panel.bandAutoFocused = true
        }

        PanelToolTip {
          visible: bandAutoSwitch.containsMouse
          text: section.panel.bandPinned
            ? Strings.T("Deixar o Wi-Fi escolher a faixa")
            : Strings.T("Ficar em ") + section.panel.bandLabel(section.panel.bandCurrent)
          fontFamily: Anatomy.sans
        }
      }
    }
  }

  // Collapsing container: the pills animate their height so toggling
  // Automatic slides the sections below into place instead of snapping.
  // `visible` only drops at a real zero, which keeps the row rendered for
  // the whole animation and takes it out of the Column's spacing once
  // it's actually gone.
  Item {
    id: bandPillsClip
    width: parent.width
    clip: true
    visible: height > 0
    height: section.panel.bandPillsVisible ? bandRow.implicitHeight : 0
    opacity: section.panel.bandPillsVisible ? 1 : 0

    Behavior on height {
      NumberAnimation { duration: section.panel.motionMove; easing.type: Easing.Bezier; easing.bezierCurve: Anatomy.ease }
    }
    Behavior on opacity {
      NumberAnimation { duration: section.panel.motionFast; easing.type: Easing.Bezier; easing.bezierCurve: Anatomy.ease }
    }

    Row {
      id: bandRow
      width: parent.width
      spacing: Style.space(6)

      readonly property int count: Math.max(1, section.panel.bandAvailable.length)
      readonly property real cellWidth: (width - spacing * (count - 1)) / count

      // Wrapper takes modelData/index from the Repeater's delegate
      // context, which doesn't bind into nested `component` declarations,
      // and passes them down explicitly -- same shape as the network
      // list delegate.
      Repeater {
        model: section.panel.bandAvailable

        delegate: Item {
          required property var modelData
          required property int index
          width: bandRow.cellWidth
          height: bandPill.implicitHeight

          BandPill {
            id: bandPill
            panel: section.panel
            band: modelData
            slot: index
            width: parent.width
          }
        }
      }
    }
  }

  // One Wi-Fi band pill. `active` (fill) is the band actually in use and
  // `selected` (bold) is the pinned choice; with Automatic on nothing is
  // pinned, so only the live band lights up and the two can no longer read as
  // a contradiction. They land on the same pill once a band is pinned.
  component BandPill: Button {
    id: pill
    property var panel
    required property string band
    required property int slot

    // "2,4 GHz  54%": the signal this band arrives at, when it was heard.
    readonly property int pct: panel.bandPercent(band)
    text: panel.bandLabel(band) + (pct >= 0 ? "  " + pct + "%" : "")
    tooltipText: panel.bandTooltip(band) + (pct >= 0 ? " · " + Strings.T("chega com ") + pct + "%" : "")
    fontSize: Style.font.bodySmall
    foreground: Anatomy.text
    fontFamily: Anatomy.mono
    horizontalPadding: Style.spacing.controlPaddingX
    verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
    bordered: true

    active: panel.bandCurrent === band
    selected: panel.bandEffective === band
    hasCursor: panel.cursorActive && panel.focusSection === "band"
      && !panel.bandAutoFocused && panel.bandIndex === slot

    onClicked: panel.setBand(band)

    onHovered: function(isHovered) {
      if (!isHovered) return
      panel.cursorActive = true
      panel.focusSection = "band"
      panel.bandIndex = pill.slot
    }
  }
}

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

// Scrollable network list — cap the height so a busy neighbourhood
// doesn't push the popup off-screen. ListView (vs Repeater+Column)
// gives us positionViewAtIndex for free, which is what keeps the
// keyboard-selected row scrolled into view as j/k walk past the
// visible window.
ListView {
  id: networkList
  // The panel (Panel.qml): state, actions and cursor.
  property var panel

  // A row was right-clicked at (x, y) of `source` (see NetRowMenu).
  signal menuRequested(var net, Item source, real x, real y)

  visible: panel.wifiStationAvailable
  height: Math.min(contentHeight, Style.space(240))
  spacing: Style.space(4)
  clip: true
  boundsBehavior: Flickable.StopAtBounds
  interactive: contentHeight > height

  ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

  model: panel.wifiStationAvailable ? panel.wifiNetworks : []
  currentIndex: panel.selectedIndex
  onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)

  // Wrapper takes the required props from ListView's delegate context
  // (which doesn't bind into NetRow) and passes them down explicitly.
  delegate: Item {
    required property var modelData
    required property int index
    readonly property string sectionTitle: networkList.panel.wifiSectionTitle(index)
    width: ListView.view.width
    height: delegateColumn.implicitHeight

    Column {
      id: delegateColumn
      width: parent.width
      spacing: Style.space(4)

      PanelSectionHeader {
        visible: sectionTitle !== ""
        text: sectionTitle
        foreground: networkList.panel.bar.foreground
        fontFamily: networkList.panel.bar.fontFamily
        height: visible ? implicitHeight : 0
      }

      NetRow {
        id: row
        width: parent.width
        panel: networkList.panel
        net: modelData
        index: parent.parent.index
        onMenuRequested: function(x, y) { networkList.menuRequested(modelData, row, x, y) }
      }
    }
  }
}

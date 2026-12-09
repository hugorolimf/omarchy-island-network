import QtQuick
import QtQuick.Controls
import Quickshell.Networking
import "../io.github.hugorolimf.kit/ui"
import qs.Commons
import "Strings.js" as Strings

// The Wi-Fi list: saved networks first, then the others. The ListView runs
// on `networkModel`, which NetNetworks changes row by row, so delegates
// stay alive across scans and a row that really changes place slides there.
// Height is capped so a busy neighbourhood doesn't push the popup off
// screen; positionViewAtIndex keeps the keyboard row in view.
Item {
  id: listRoot
  // The panel (Panel.qml): state, actions and cursor.
  property var panel

  // A row was right-clicked at (x, y) of `source` (see NetRowMenu).
  signal menuRequested(var net, Item source, real x, real y)

  readonly property bool radioOn: Networking.wifiEnabled
  readonly property bool hasRows: panel.wifiNetworks.length > 0
  // The first scan is still out: placeholder rows instead of an empty gap.
  readonly property bool loading: radioOn && !hasRows && (panel.scanning || !panel.scanSettled)
  readonly property bool empty: radioOn && !hasRows && !loading

  visible: panel.wifiStationAvailable && radioOn
  implicitHeight: hasRows ? networkList.height : (loading ? skeleton.implicitHeight : emptyText.implicitHeight)

  ListView {
    id: networkList
    readonly property var panel: listRoot.panel
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    visible: listRoot.hasRows
    height: Math.min(contentHeight, Style.space(240))
    spacing: Style.space(4)
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height
    // Rows are cheap and the list is short: build them all, so scrolling
    // never waits for a delegate.
    cacheBuffer: Style.space(480)

    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

    model: panel.networkModel
    currentIndex: panel.selectedIndex
    onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)

    add: Transition {
      NumberAnimation { property: "opacity"; from: 0; to: 1; duration: listRoot.panel.motionMove; easing.type: Easing.Bezier; easing.bezierCurve: Anatomy.ease }
    }
    remove: Transition {
      NumberAnimation { property: "opacity"; to: 0; duration: listRoot.panel.motionFast; easing.type: Easing.Bezier; easing.bezierCurve: Anatomy.ease }
    }
    move: Transition {
      NumberAnimation { property: "y"; duration: listRoot.panel.motionMove; easing.type: Easing.Bezier; easing.bezierCurve: Anatomy.ease }
    }
    // Finishes the fade too, in case a move interrupts a row's fade-in.
    displaced: Transition {
      NumberAnimation { property: "y"; duration: listRoot.panel.motionMove; easing.type: Easing.Bezier; easing.bezierCurve: Anatomy.ease }
      NumberAnimation { property: "opacity"; to: 1; duration: listRoot.panel.motionFast }
    }

    // Roles come in as required properties and go to NetRow as one plain
    // object, the shape the rest of the panel uses for a row.
    delegate: Item {
      id: entry
      required property int index
      required property string ssid
      required property bool connected
      required property bool known
      required property string group
      required property int strength
      required property int security
      readonly property var net: ({ ssid: ssid, connected: connected, known: known, group: group, strength: strength, security: security })
      readonly property string sectionTitle: listRoot.panel.wifiSectionTitle(index)
      width: ListView.view ? ListView.view.width : 0
      height: entryColumn.implicitHeight

      Column {
        id: entryColumn
        width: parent.width
        spacing: Style.space(4)

        PanelSectionHeader {
          visible: entry.sectionTitle !== ""
          text: entry.sectionTitle
          foreground: listRoot.panel.bar.foreground
          fontFamily: listRoot.panel.bar.fontFamily
          height: visible ? implicitHeight : 0
        }

        NetRow {
          id: row
          width: parent.width
          panel: listRoot.panel
          net: entry.net
          index: entry.index
          onMenuRequested: function(x, y) { listRoot.menuRequested(entry.net, row, x, y) }
        }
      }
    }
  }

  NetListSkeleton {
    id: skeleton
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    panel: listRoot.panel
    active: listRoot.loading
  }

  Text {
    id: emptyText
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    visible: listRoot.empty
    topPadding: Style.space(6)
    bottomPadding: Style.space(6)
    horizontalAlignment: Text.AlignHCenter
    textFormat: Text.PlainText
    text: Strings.T("Nenhuma rede encontrada")
    color: Anatomy.muted
    font.family: Anatomy.sans
    font.pixelSize: Style.font.bodySmall
  }
}

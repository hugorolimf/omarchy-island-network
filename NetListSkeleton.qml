import QtQuick
import "../io.github.hugorolimf.kit/ui"
import qs.Commons

// Placeholder rows while the first scan is out: the shape of a network row
// (bars, a name) in a faint tone that breathes gently. It breathes only
// while `active` (the scan gives up after a few seconds at most) and fades
// out when the rows arrive.
Item {
  id: skeleton
  property var panel
  property bool active: false
  readonly property int rows: 3

  visible: opacity > 0
  opacity: active ? 1 : 0
  implicitHeight: column.implicitHeight
  Behavior on opacity { NumberAnimation { duration: skeleton.panel.motionFast } }

  Column {
    id: column
    width: parent.width
    spacing: Style.space(4)

    Repeater {
      model: skeleton.rows

      delegate: Item {
        required property int index
        width: column.width
        height: Style.font.title + Style.spacing.rowPaddingX

        Rectangle {
          id: dot
          anchors.left: parent.left
          anchors.leftMargin: Style.space(10)
          anchors.verticalCenter: parent.verticalCenter
          width: Style.font.title
          height: width
          radius: width / 2
          color: Anatomy.hover
        }

        Rectangle {
          anchors.left: dot.right
          anchors.leftMargin: Style.space(10)
          anchors.verticalCenter: parent.verticalCenter
          // Different lengths read as names rather than a grid.
          width: (parent.width - dot.width - Style.space(30)) * [0.55, 0.4, 0.68][index % 3]
          height: Math.round(Style.font.body * 0.7)
          radius: Anatomy.chipRadius
          color: Anatomy.hover
        }
      }
    }
  }

  // The breathing is on the rows, the show/hide fade on the whole item.
  SequentialAnimation {
    running: skeleton.active && skeleton.visible
    loops: Animation.Infinite
    onRunningChanged: if (!running) column.opacity = 1
    NumberAnimation { target: column; property: "opacity"; from: 1; to: 0.55; duration: 650; easing.type: Easing.InOutSine }
    NumberAnimation { target: column; property: "opacity"; from: 0.55; to: 1; duration: 650; easing.type: Easing.InOutSine }
  }
}

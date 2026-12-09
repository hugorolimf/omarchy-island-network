import QtQuick
import "../io.github.hugorolimf.kit/ui"

// A small arc that turns while `running`, for an action in flight. It hides
// and stops the moment `running` drops, so nothing keeps moving once the
// action settles. The turn runs on the render thread (RotationAnimator).
Item {
  id: spinner
  property bool running: false
  property real size: 14
  property color color: Anatomy.hi

  implicitWidth: size
  implicitHeight: size
  visible: running

  AnatomyIcon {
    id: arc
    anchors.fill: parent
    // Three quarters of a circle, starting at the top.
    path: "M12 4.5a7.5 7.5 0 1 1-7.5 7.5"
    size: spinner.size
    strokeWidth: 1.8
    color: spinner.color
  }

  RotationAnimator {
    target: arc
    from: 0
    to: 360
    duration: 800
    loops: Animation.Infinite
    running: spinner.running && spinner.visible
    onRunningChanged: if (!running) arc.rotation = 0
  }
}

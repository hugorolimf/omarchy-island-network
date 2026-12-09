import QtQuick
import "../io.github.hugorolimf.kit/ui"

// Wi-Fi bars in anatomy strokes: the dot and the arcs the signal lights,
// the rest dimmed. Each arc fades between lit and dim, so a signal change
// eases over instead of snapping; nothing moves while the signal holds.
Item {
  id: glyph
  property int strength: 0        // percent
  property real size: 16
  property real strokeWidth: 1.4
  property color color: Anatomy.hi
  property color dimColor: Anatomy.lo
  property int duration: 160

  readonly property int bars: strength >= 75 ? 3 : strength >= 50 ? 2 : strength >= 25 ? 1 : 0

  implicitWidth: size
  implicitHeight: size

  AnatomyIcon {
    anchors.fill: parent
    path: Anatomy.icons.wifiDot
    size: glyph.size
    strokeWidth: glyph.strokeWidth
    color: glyph.color
    Behavior on color { ColorAnimation { duration: glyph.duration } }
  }

  // A Repeater rather than an inline component: delegates see `glyph`.
  Repeater {
    model: [Anatomy.icons.wifi1, Anatomy.icons.wifi2, Anatomy.icons.wifi3]

    delegate: AnatomyIcon {
      required property string modelData
      required property int index
      anchors.fill: parent
      path: modelData
      size: glyph.size
      strokeWidth: glyph.strokeWidth
      color: glyph.bars > index ? glyph.color : glyph.dimColor
      Behavior on color { ColorAnimation { duration: glyph.duration; easing.type: Easing.Bezier; easing.bezierCurve: Anatomy.ease } }
    }
  }
}

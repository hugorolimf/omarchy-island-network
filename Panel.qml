import QtQuick
import Quickshell
import Quickshell.Io
import "../io.github.hugorolimf.kit/ui"
import qs.Commons

// Top layer of the network panel (see NetState for the chain): the bar
// button, the IPC target and the popup. The popup's content is NetBody,
// built only while the popup is on screen.
NetCursor {
  id: root

  IpcHandler {
    target: "omarchy.network"

    function open() { root.open() }
    function close() { root.close() }
    function show() { root.open() }
    function hide() { root.close() }
    function toggle() { root.toggle() }
    function toggleNetwork() { root.toggleNetwork() }
    // Compat routes for configs that summon the centered cards through the
    // network target; both cards are their own plugins now.
    function showQr() { root.summonWifiQr(true) }
    function speedTest() { root.summonSpeedTest() }
  }

  // When the passphrase prompt closes (Esc / Cancel / success) give the keys
  // back to the key catcher, so j/k/Enter work again without a click.
  onPasswordSsidChanged: {
    if (passwordSsid === "" && opened) {
      passwordText = ""
      Qt.callLater(function() { if (body.item) body.item.forceActiveFocus() })
    }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.icon

    // open() is enough: opening starts the reads and defers the PHY scan
    // past the first frame (see NetNetworks.refresh).
    onPressed: function(b) {
      if (root.opened) root.close()
      else root.open()
    }
  }

  // The panel's height follows its content while open (networks found,
  // details unfolding, the radio switched), but only once the content is
  // built: before that it would grow from 0 on every open.
  property bool bodyReady: false
  property real panelHeight: body.item ? body.item.contentHeightHint : 0
  Behavior on panelHeight {
    enabled: root.opened && root.bodyReady
    NumberAnimation { duration: root.motionMove; easing.type: Easing.Bezier; easing.bezierCurve: Anatomy.ease }
  }

  // Keyboard-driven popup anchored to the bar icon. KeyboardPanel handles the
  // layer-shell window (focus on open, screen, position under the icon,
  // outside click, fade, popout coordination).
  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: body.item
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(root.panelHeight)

    // Content exists only while the panel is on screen (open or fading out):
    // closed, it used to stay built for nothing, one copy per monitor.
    Loader {
      id: body
      anchors.fill: parent
      active: panel.visible
      onLoaded: Qt.callLater(function() { root.bodyReady = body.status === Loader.Ready })
      onActiveChanged: if (!active) root.bodyReady = false

      sourceComponent: NetBody {
        anchors.fill: parent
        panel: root
      }
    }
  }
}

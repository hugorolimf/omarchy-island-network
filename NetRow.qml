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

// A single Wi-Fi network entry. Collapses to a one-line pill normally;
// expands inline to a passphrase prompt (NetPasswordPrompt) when the user
// picks a network that requires credentials we do not have. Clicking a
// connected row disconnects; right-clicking asks for the row menu.
CursorSurface {
  id: row
  // The panel (Panel.qml): state, actions and cursor.
  property var panel
  required property var net
  required property int index

  // Right click at (x, y), in this row's coordinates (see NetRowMenu).
  signal menuRequested(real x, real y)

  readonly property bool isConnected: net && net.connected
  readonly property bool isKnown: !!(net && net.known)
  readonly property bool requiresCredentials: net ? panel.requiresCredentials(net.security) : false
  readonly property bool isEnterprise: net
    ? (net.security === WifiSecurityType.Wpa2Eap || net.security === WifiSecurityType.WpaEap)
    : false
  readonly property bool canForget: panel.canForgetNetwork(net)
  readonly property bool isSelected: panel.focusSection === "wifi" && panel.selectedIndex === index
  readonly property bool forgetFocused: isSelected && panel.wifiActionFocused && canForget
  readonly property bool forgetVisible: canForget && (!requiresCredentials || forgetFocused || rightMouse.containsMouse)

  hasCursor: panel.cursorActive && isSelected && !panel.wifiActionFocused
  current: isConnected
  foreground: Anatomy.text
  // Gate on the matching *Kind/*Reason being non-empty so a hidden-SSID
  // row (ssid == "") doesn't match the "" defaults of actionSsid etc.
  readonly property bool isBusy: panel.actionKind !== "" && panel.actionSsid === (net ? net.ssid : "")
  readonly property bool isFailed: panel.failureReason !== "" && panel.failureSsid === (net ? net.ssid : "")
  readonly property bool isPasswordOpen: panel.passwordSsid !== "" && panel.passwordSsid === (net ? net.ssid : "")

  function submitCredentials() {
    var p = panel
    if (!net || p.busy || p.passwordText.length === 0) return
    if (!isEnterprise) return p.connectWithPassphrase(net.ssid, p.passwordText)
    if (p.identityText.length > 0 && p.domainText.trim().length > 0)
      p.connectEnterprise(net.ssid, p.identityText, p.domainText.trim(), p.passwordText)
  }

  // Moves the panel's cursor onto this row (or its Forget button).
  function takeCursor(onForget) {
    panel.cursorActive = true
    panel.focusSection = "wifi"
    panel.selectedIndex = row.index
    panel.wifiActionFocused = onForget
  }

  Connections {
    target: row.net ? row.panel.networkForSsid(row.net.ssid) : null
    function onConnectionFailed(reason) {
      var p = row.panel
      // Background auto-connect retries fire this too; only reprompt for
      // the connect started from this panel. Checked before
      // failNetworkAction, which clears the action state.
      var ours = p.actionKind === "connect" && p.actionSsid === (row.net.ssid || "")
      p.failNetworkAction(p.networkForSsid(row.net.ssid), reason)
      if (ours && p.shouldRepromptPassphrase(reason, row.requiresCredentials)) p.openPasswordPrompt(row.net.ssid)
    }
    function onConnectedChanged() {
      if (row.net) row.panel.checkActionCompletion(row.panel.networkForSsid(row.net.ssid))
    }
    function onKnownChanged() {
      if (row.net) row.panel.checkActionCompletion(row.panel.networkForSsid(row.net.ssid))
    }
    function onStateChangingChanged() {
      if (row.net) row.panel.checkActionCompletion(row.panel.networkForSsid(row.net.ssid))
    }
  }

  readonly property string statusText: {
    var p = panel
    if (!net) return ""
    if (isPasswordOpen) return p.unverifiedSsid === net.ssid ? Strings.T("Confirme o servidor para reconectar") : ""
    if (isBusy && p.actionKind === "connect") return Strings.T("Conectando…")
    if (isBusy && p.actionKind === "disconnect") return Strings.T("Desconectando…")
    if (isBusy && p.actionKind === "forget") return Strings.T("Esquecendo…")
    if (isFailed) return p.failureReason || Strings.T("Falhou")
    if (isConnected) return Strings.T("Conectado · ") + (net.signal || 0) + "%"
    if (p.legacySsids.indexOf(net.ssid) >= 0) return Strings.T("Confirme o servidor para reconectar")
    return ""
  }

  readonly property color statusColor: {
    if (isFailed) return Anatomy.red
    if (isBusy) return Anatomy.text
    if (isConnected) return Anatomy.muted
    return Anatomy.muted
  }

  readonly property var wifiPaths: panel.wifiPaths(net ? net.signal : 0)

  implicitHeight: rowBody.implicitHeight + (isPasswordOpen ? passwordPanel.implicitHeight + Style.spacing.md : 0)

  MouseArea {
    id: rowMouse
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    height: rowBody.implicitHeight
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    enabled: !row.panel.busy

    // Move the cursor here when the mouse enters; mouse leaving doesn't
    // clear it (so the cursor stays where the mouse last was and
    // subsequent j/k pick up from this row).
    onContainsMouseChanged: if (containsMouse) row.takeCursor(false)

    onClicked: function(mouse) {
      if (!row.net) return
      // Resync cursor in case keyboard nav moved it away while the mouse
      // stayed parked on this row — the click target is unambiguously here.
      row.takeCursor(false)
      if (mouse.button === Qt.RightButton) {
        row.menuRequested(mouse.x, mouse.y)
        return
      }
      if (row.isConnected) {
        row.panel.disconnectRow(row.net.ssid)
        return
      }
      if (row.requiresCredentials && !row.isKnown) {
        row.panel.openPasswordPrompt(row.net.ssid)
        return
      }
      row.panel.connectSaved(row.net)
    }
  }

  Item {
    id: rowBody
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.leftMargin: Style.space(10)
    anchors.rightMargin: Style.space(10)
    implicitHeight: Math.max(networkIcon.implicitHeight, networkInfo.implicitHeight, rightAction.implicitHeight) + Style.spacing.rowPaddingX

    // Signal bars: lit arcs over the dimmed remainder.
    Item {
      id: networkIcon
      implicitWidth: Style.font.title
      implicitHeight: Style.font.title
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter

      AnatomyIcon {
        anchors.fill: parent
        visible: row.wifiPaths.off !== ""
        path: row.wifiPaths.off
        size: Style.font.title
        color: Anatomy.lo
      }

      AnatomyIcon {
        anchors.fill: parent
        path: row.wifiPaths.on
        size: Style.font.title
        color: row.isFailed ? Anatomy.red : Anatomy.hi
      }
    }

    // The right edge shows a lock for networks that require credentials and
    // reveals Forget on hover. Known passwordless networks show Forget
    // directly rather than reserving an invisible or misleading target.
    Item {
      id: rightAction
      visible: row.requiresCredentials || row.canForget
      width: Style.space(22)
      implicitHeight: Style.space(22)
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter

      AnatomyIcon {
        id: lockIndicator
        visible: row.requiresCredentials || row.forgetVisible
        anchors.centerIn: parent
        path: row.forgetVisible ? Anatomy.icons.close : Anatomy.icons.lock
        size: Style.font.subtitle
        color: row.forgetVisible ? Anatomy.red : Anatomy.mid
      }

      BorderSurface {
        anchors.fill: parent
        visible: row.forgetFocused || rightMouse.containsMouse
        color: Anatomy.urgentFill
        borderSpec: Border.none()
        radius: Anatomy.chipRadius
        z: -1
      }

      MouseArea {
        id: rightMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        enabled: row.canForget && !row.panel.busy
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onContainsMouseChanged: if (containsMouse) row.takeCursor(true)
        onClicked: if (row.net) row.panel.forget(row.net)
      }

      PanelToolTip {
        visible: rightMouse.containsMouse || row.forgetFocused
        text: Strings.T("Esquecer rede")
        fontFamily: Anatomy.sans
      }
    }

    Column {
      id: networkInfo
      spacing: Style.space(1)
      anchors.left: networkIcon.right
      anchors.leftMargin: Style.space(10)
      anchors.right: rightAction.visible ? rightAction.left : parent.right
      anchors.rightMargin: rightAction.visible ? Style.space(8) : 0
      anchors.verticalCenter: parent.verticalCenter

      Text {
        textFormat: Text.PlainText
        text: row.net ? (row.net.ssid || Strings.T("Oculta")) : ""
        color: row.isConnected || row.hasCursor ? Anatomy.strong : Anatomy.text
        font.family: Anatomy.sans
        font.pixelSize: Style.font.body
        font.weight: row.isConnected ? Font.Medium : Font.Normal
        elide: Text.ElideRight
        width: parent.width
      }
      Text {
        textFormat: Text.PlainText
        // Signal strength is conveyed by the wifi-bars icon and the
        // right-edge glyph/buttons carry protection or forget affordances,
        // so the second line only carries action status (Conectando…,
        // Conectado, Falhou, etc.). Collapses to zero height when empty
        // so rows without status keep a tight one-line look.
        text: row.statusText.toUpperCase()
        visible: row.statusText !== ""
        height: visible ? implicitHeight : 0
        color: row.statusColor
        font.family: Anatomy.mono
        font.pixelSize: Style.font.caption
        font.letterSpacing: Anatomy.labelSpacing / 2
        elide: Text.ElideRight
        width: parent.width
      }
    }
  }

  NetPasswordPrompt {
    id: passwordPanel
    row: row
    panel: row.panel
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: rowMouse.bottom
    anchors.leftMargin: Style.space(10)
    anchors.rightMargin: Style.space(10)
    anchors.topMargin: Style.space(4)
  }
}

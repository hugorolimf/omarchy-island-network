import QtQuick
import QtQuick.Controls
import Quickshell.Io
import Quickshell.Networking
import "../io.github.hugorolimf.kit/ui"
import qs.Commons
import "Strings.js" as Strings

// Right-click menu of a Wi-Fi row: connect or disconnect, and forget a saved
// network (the connected one too). One instance lives in NetBody, outside the
// ListView, because rows are rebuilt on every scan and would take an open
// menu down with them. It keeps the SSID, not the row, and reads the
// network's current snapshot when an item is chosen.
// "Mostrar senha" reads a saved passphrase only when asked
// (scripts/wifi-password.sh, over stdout) and drops it when the menu closes.
Popup {
  id: menu
  // The panel (Panel.qml): state, actions and cursor.
  property var panel
  property string ssid: ""
  property var items: []
  property int currentIndex: 0
  // "" | "loading" | "shown" | "failed"
  property string revealState: ""
  property string secret: ""

  readonly property string eyeIcon: "M2.5 12s3.5-6.5 9.5-6.5 9.5 6.5 9.5 6.5-3.5 6.5-9.5 6.5S2.5 12 2.5 12zM12 9.5a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5z"
  readonly property string copyIcon: "M9 9h10v10H9zM5 15V5h10"

  readonly property int rowHeight: Math.round(Style.font.body * 2.1)

  width: Style.space(170)
  padding: Style.spacing.xs
  margins: Style.space(6)
  focus: true
  closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

  function currentNet() {
    var i = panel.wifiIndexForSsid(ssid)
    return i >= 0 ? panel.wifiNetworks[i] : null
  }

  function buildItems(net) {
    var list = []
    if (net.connected) list.push({ id: "disconnect", label: Strings.T("Desconectar"), icon: Anatomy.icons.close })
    else list.push({ id: "connect", label: Strings.T("Conectar"), icon: Anatomy.icons.wifi1 + Anatomy.icons.wifiDot })
    if (canReveal(net)) list.push({ id: "reveal", label: Strings.T("Mostrar senha"), icon: eyeIcon })
    if (net.known) list.push({ id: "forget", label: Strings.T("Esquecer rede"), icon: Anatomy.icons.close, danger: true })
    return list
  }

  // Saved networks with a passphrase or WEP key; 802.1X logins are not shown.
  function canReveal(net) {
    if (!net || !net.known || !panel.requiresCredentials(net.security)) return false
    return net.security !== WifiSecurityType.Wpa2Eap && net.security !== WifiSecurityType.WpaEap
  }

  function clearSecret() {
    revealState = ""
    secret = ""
  }

  function reveal() {
    if (passProc.running) return
    revealState = "loading"
    passProc.ssid = ssid
    var script = String(Qt.resolvedUrl("scripts/wifi-password.sh")).replace(/^file:\/\//, "")
    passProc.command = ["sh", script, ssid]
    passProc.running = true
  }

  // x, y: where the click landed, in this popup's parent's coordinates.
  function show(net, px, py) {
    if (!net) return
    clearSecret()
    ssid = net.ssid
    items = buildItems(net)
    currentIndex = 0
    x = px
    y = py
    open()
  }

  function run(item) {
    if (!item) return
    if (item.id === "reveal") return reveal()
    if (item.id === "copy") { panel.copyText(secret); return close() }
    if (item.id === "hide") {
      clearSecret()
      items = buildItems(currentNet() || { ssid: ssid })
      currentIndex = 0
      return
    }
    var net = currentNet()
    close()
    if (!net || !item || panel.busy) return
    if (item.id === "disconnect") panel.disconnectRow(net.ssid)
    else if (item.id === "forget") panel.forget(net)
    else if (item.id === "connect") {
      if (panel.requiresCredentials(net.security) && !net.known) panel.openPasswordPrompt(net.ssid)
      else panel.connectSaved(net)
    }
  }

  enter: Transition {
    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Anatomy.fast; easing.type: Easing.Bezier; easing.bezierCurve: Anatomy.ease }
  }

  background: Rectangle {
    color: Anatomy.panelFill
    border.width: Anatomy.hairline
    border.color: Anatomy.rim
    radius: Anatomy.cardRadius

    AnatomyLift { radius: parent.radius; depth: 6 }
  }

  onOpened: list.forceActiveFocus()
  onClosed: clearSecret()

  Process {
    id: passProc
    property string ssid: ""
    stdout: StdioCollector { id: passOut; waitForEnd: true }
    onExited: function(exitCode) {
      var text = passOut.text
      // The menu was closed or moved to another network meanwhile.
      if (!menu.opened || ssid !== menu.ssid || menu.revealState !== "loading") return
      if (exitCode === 0 && text !== "") {
        menu.secret = text
        menu.revealState = "shown"
        menu.items = [
          { id: "copy", label: Strings.T("Copiar senha"), icon: menu.copyIcon },
          { id: "hide", label: Strings.T("Ocultar senha"), icon: menu.eyeIcon }
        ]
        menu.currentIndex = 0
      } else {
        menu.revealState = "failed"
      }
    }
  }

  contentItem: Column {
    id: list
    spacing: Style.spacing.labelGap
    focus: true

    Keys.priority: Keys.BeforeItem
    Keys.onPressed: function(event) {
      var n = menu.items.length
      if (event.key === Qt.Key_Escape) menu.close()
      else if (event.key === Qt.Key_Down || event.text === "j") menu.currentIndex = Math.min(n - 1, menu.currentIndex + 1)
      else if (event.key === Qt.Key_Up || event.text === "k") menu.currentIndex = Math.max(0, menu.currentIndex - 1)
      else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) menu.run(menu.items[menu.currentIndex])
      else return
      event.accepted = true
    }

    // Name of the network the menu acts on.
    Text {
      textFormat: Text.PlainText
      width: parent.width
      leftPadding: Style.spacing.controlPaddingX
      rightPadding: Style.spacing.controlPaddingX
      topPadding: Style.space(3)
      bottomPadding: Style.space(3)
      text: menu.ssid || Strings.T("Oculta")
      color: Anatomy.muted
      font.family: Anatomy.mono
      font.pixelSize: Style.font.caption
      font.letterSpacing: Anatomy.labelSpacing / 2
      elide: Text.ElideRight
    }

    // The saved passphrase, once asked for.
    Rectangle {
      visible: menu.revealState !== ""
      width: parent.width
      height: visible ? secretText.implicitHeight + Style.space(6) * 2 : 0
      radius: Anatomy.chipRadius
      color: Anatomy.hover
      border.width: Anatomy.hairline
      border.color: Anatomy.controlRim

      Text {
        id: secretText
        textFormat: Text.PlainText
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Style.spacing.controlPaddingX
        anchors.rightMargin: Style.spacing.controlPaddingX
        text: menu.revealState === "shown" ? menu.secret
          : menu.revealState === "loading" ? Strings.T("Lendo…")
          : Strings.T("Senha não disponível")
        color: menu.revealState === "shown" ? Anatomy.strong : (menu.revealState === "failed" ? Anatomy.red : Anatomy.muted)
        font.family: menu.revealState === "shown" ? Anatomy.mono : Anatomy.sans
        font.pixelSize: Style.font.body
        wrapMode: Text.WrapAnywhere
      }
    }

    Repeater {
      model: menu.items

      delegate: Rectangle {
        required property var modelData
        required property int index
        readonly property bool hot: index === menu.currentIndex
        readonly property color tone: modelData.danger ? Anatomy.red : (hot ? Anatomy.strong : Anatomy.text)
        width: list.width
        height: menu.rowHeight
        radius: Anatomy.chipRadius
        color: hot ? (modelData.danger ? Anatomy.urgentFill : Anatomy.hover) : "transparent"
        opacity: menu.panel.busy ? 0.5 : 1

        AnatomyIcon {
          id: itemIcon
          anchors.left: parent.left
          anchors.leftMargin: Style.spacing.controlPaddingX
          anchors.verticalCenter: parent.verticalCenter
          path: parent.modelData.icon
          size: Math.round(Style.font.body)
          color: parent.tone
        }

        Text {
          textFormat: Text.PlainText
          anchors.left: itemIcon.right
          anchors.leftMargin: Style.space(8)
          anchors.right: parent.right
          anchors.rightMargin: Style.spacing.controlPaddingX
          anchors.verticalCenter: parent.verticalCenter
          text: parent.modelData.label
          color: parent.tone
          font.family: Anatomy.sans
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }

        MouseArea {
          anchors.fill: parent
          hoverEnabled: true
          enabled: !menu.panel.busy
          cursorShape: Qt.PointingHandCursor
          onPositionChanged: menu.currentIndex = parent.index
          onClicked: menu.run(parent.modelData)
        }
      }
    }
  }
}

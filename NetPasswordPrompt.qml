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
import "Enterprise.js" as Enterprise
import "Strings.js" as Strings

// Inline passphrase prompt under a NetRow — shown when we hit a protected
// network we don't have saved credentials for, or when a connect fails
// because the saved passphrase is wrong. Submitting (Enter or the check
// button) fires connect; Esc cancels back to the row.
Item {
  id: prompt
  // The NetRow this prompt belongs to.
  property var row
  // The panel (Panel.qml): state, actions and cursor.
  property var panel

  visible: row.isPasswordOpen
  implicitHeight: (idField.visible ? idField.implicitHeight + domainField.implicitHeight + Style.space(8) : 0) + pwField.implicitHeight + Style.spacing.rowGap
  height: implicitHeight

  Timer {
    id: failureTimer
    interval: 2000
    running: prompt.row.isFailed && prompt.row.isPasswordOpen
    onTriggered: {
      prompt.panel.failureSsid = ""
      prompt.panel.failureReason = ""
      pwField.forceActiveFocus()
    }
  }

  TextField {
    id: idField
    visible: prompt.row.isEnterprise && !prompt.row.isBusy && !prompt.row.isFailed
    anchors.left: parent.left
    anchors.right: connectPwBtn.left
    anchors.top: parent.top
    anchors.rightMargin: Style.space(6)
    placeholderText: Strings.T("Identidade (usuario@dominio)")
    font.family: Anatomy.sans
    font.pixelSize: Style.font.body
    foreground: Anatomy.strong
    horizontalPadding: Style.spacing.controlGap
    verticalPadding: Style.spacing.controlPaddingY
    enabled: !prompt.row.isBusy
    text: prompt.row.isPasswordOpen ? prompt.panel.identityText : ""

    onAccepted: domainField.forceActiveFocus()
    onTextChanged: {
      var p = prompt.panel
      if (!prompt.row.isPasswordOpen || text === p.identityText) return
      // Keep the server in step with the identity's domain until the
      // user types a server of their own.
      if (p.domainText === Enterprise.serverDomainFor(p.identityText)) p.domainText = Enterprise.serverDomainFor(text)
      p.identityText = text
    }
    Keys.onEscapePressed: prompt.panel.cancelPasswordPrompt()

    onVisibleChanged: if (visible) Qt.callLater(forceActiveFocus)
    Component.onCompleted: if (visible) Qt.callLater(forceActiveFocus)
  }

  // The authentication server's domain: its certificate must match it.
  TextField {
    id: domainField
    visible: idField.visible
    anchors.left: parent.left
    anchors.right: connectPwBtn.left
    anchors.top: idField.bottom
    anchors.topMargin: Style.space(4)
    anchors.rightMargin: Style.space(6)
    placeholderText: Strings.T("Servidor (ex.: radius.empresa.com)")
    font.family: Anatomy.sans
    font.pixelSize: Style.font.body
    foreground: Anatomy.strong
    horizontalPadding: Style.spacing.controlGap
    verticalPadding: Style.spacing.controlPaddingY
    enabled: !prompt.row.isBusy
    text: prompt.row.isPasswordOpen ? prompt.panel.domainText : ""

    onAccepted: pwField.forceActiveFocus()
    onTextChanged: if (prompt.row.isPasswordOpen && text !== prompt.panel.domainText) prompt.panel.domainText = text
    Keys.onEscapePressed: prompt.panel.cancelPasswordPrompt()
  }

  TextField {
    id: pwField
    visible: !prompt.row.isBusy && !prompt.row.isFailed
    anchors.left: parent.left
    anchors.right: connectPwBtn.left
    anchors.bottom: parent.bottom
    anchors.bottomMargin: Style.spacing.rowGap / 2
    anchors.rightMargin: Style.space(6)
    password: true
    placeholderText: Strings.T("Senha")
    font.family: Anatomy.sans
    font.pixelSize: Style.font.body
    foreground: Anatomy.strong
    horizontalPadding: Style.spacing.controlGap
    verticalPadding: Style.spacing.controlPaddingY
    enabled: !prompt.row.isBusy
    text: prompt.row.isPasswordOpen ? prompt.panel.passwordText : ""

    onAccepted: prompt.row.submitCredentials()
    onTextChanged: if (prompt.row.isPasswordOpen && text !== prompt.panel.passwordText) prompt.panel.passwordText = text
    Keys.onEscapePressed: prompt.panel.cancelPasswordPrompt()

    onVisibleChanged: if (visible && !prompt.row.isEnterprise) Qt.callLater(forceActiveFocus)
    Component.onCompleted: if (visible && !prompt.row.isEnterprise) Qt.callLater(forceActiveFocus)
  }

  BorderSurface {
    id: statusMsgWrapper
    visible: prompt.row.isBusy || prompt.row.isFailed
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    height: Style.spacing.controlHeight
    color: prompt.row.isFailed ? Anatomy.urgentFill : Anatomy.card
    borderSpec: Border.none()
    border.width: Anatomy.hairline
    border.color: prompt.row.isFailed ? Anatomy.alpha(Anatomy.red, 0.35) : Anatomy.controlRim
    radius: Anatomy.cardRadius

    Text {
      textFormat: Text.PlainText
      anchors.fill: parent
      horizontalAlignment: Text.AlignHCenter
      verticalAlignment: Text.AlignVCenter
      text: prompt.row.isFailed ? Strings.T("Senha incorreta") : Strings.T("Conectando…")
      color: prompt.row.isFailed ? Anatomy.red : Anatomy.text
      font.family: Anatomy.sans
      font.pixelSize: Style.font.bodySmall
    }
  }

  // 22×22 right-anchored to line up with the row's lock above. Esc closes
  // the prompt (handled by pwField.Keys.onEscapePressed)
  // so there's no separate cancel button.
  PanelActionButton {
    id: connectPwBtn
    visible: !prompt.row.isBusy && !prompt.row.isFailed
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    enabled: prompt.row.net && pwField.text.length > 0 && (!prompt.row.isEnterprise || (idField.text.length > 0 && domainField.text.trim().length > 0))
    tooltipText: Strings.T("Conectar")
    foreground: Anatomy.hi
    fontFamily: Anatomy.sans
    onClicked: prompt.row.submitCredentials()

    AnatomyIcon {
      anchors.centerIn: parent
      path: Anatomy.icons.check
      size: Style.font.subtitle
      strokeWidth: 1.8
      color: connectPwBtn.enabled ? Anatomy.blue : Anatomy.lo
    }
  }
}

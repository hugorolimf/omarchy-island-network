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

// Wi-Fi on or off, said in words, with what it means right now. The
// whole row is the switch (the header's last cursor stop); off with no
// cable it turns red, on with no network it waits in amber.
StateHero {
  id: wifiRow
  // The panel (Panel.qml): state, actions and cursor.
  property var panel

  readonly property bool on: Networking.wifiEnabled
  readonly property int sig: panel.kind === "wifi" ? Math.max(0, panel.signalStrength) : 0
  readonly property bool joining: panel.actionKind === "connect" && panel.actionSsid !== ""
  visible: panel.canToggleWifi
  title: "Wi-Fi"
  stateText: on ? Strings.T("LIGADO") : Strings.T("DESLIGADO")
  detail: {
    var p = panel
    if (!on) return p.kind === "ethernet" ? Strings.T("Desligado; a internet vem pelo cabo.") : Strings.T("Desligado: sem internet sem fio.")
    if (joining) return Strings.T("Conectando a ") + p.actionSsid + "…"
    if (p.kind === "wifi") {
      var name = p.connectedWifiNetwork && p.connectedWifiNetwork.name ? p.connectedWifiNetwork.name : (p.info.ssid || "Wi-Fi")
      return Strings.T("Conectado a ") + name + (sig >= 67 ? Strings.T(", sinal forte.") : sig >= 34 ? Strings.T(", sinal médio.") : Strings.T(", sinal fraco."))
    }
    if (p.kind === "ethernet") return Strings.T("Ligado; a internet vem pelo cabo.")
    return Strings.T("Ligado, sem rede: escolha uma abaixo.")
  }
  tooltip: panel.toggleHint
  iconPath: Anatomy.icons.wifi1 + Anatomy.icons.wifiDot
  layers: [
    { d: Anatomy.icons.wifi2, a: on && (panel.kind !== "wifi" || sig >= 34) ? 1 : 0.3 },
    { d: Anatomy.icons.wifi3, a: on && (panel.kind !== "wifi" || sig >= 67) ? 1 : 0.3 }
  ]
  iconColor: on ? Anatomy.hi : Anatomy.mid
  marked: !on
  checked: on
  alert: (!on && panel.kind !== "ethernet") || (on && panel.kind === "disconnected" && !joining)
  tone: on ? Anatomy.amber : Anatomy.red
  hasCursor: panel.toggleHeaderHasCursor
  onHovered: function(isHovered) { if (isHovered) panel.setHeaderCursor(panel.toggleHeaderIndex) }
  onToggled: panel.toggleNetwork()
}

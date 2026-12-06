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

// DNS provider selection: one pill per provider omarchy-dns knows.
Column {
  id: section
  // The panel (Panel.qml): state, actions and cursor.
  property var panel

  spacing: Style.space(10)

  PanelSectionHeader {
    text: Strings.T("SERVIDOR DNS")
    foreground: section.panel.bar.foreground
    fontFamily: section.panel.bar.fontFamily
  }

  Row {
    id: dnsRow
    width: parent.width
    spacing: Style.space(6)

    readonly property int count: 4
    readonly property real cellWidth: (width - spacing * (count - 1)) / count

    DnsProviderPill {
      panel: section.panel
      provider: "DHCP"
      index: 0
      tooltipText: Strings.T("Usar o DNS da rede (DHCP)")
      width: dnsRow.cellWidth
      onClicked: section.panel.setDns(provider)
    }

    DnsProviderPill {
      panel: section.panel
      provider: "Cloudflare"
      index: 1
      tooltipText: Strings.T("Usar o DNS da Cloudflare")
      width: dnsRow.cellWidth
      onClicked: section.panel.setDns(provider)
    }

    DnsProviderPill {
      panel: section.panel
      provider: "Google"
      index: 2
      tooltipText: Strings.T("Usar o DNS do Google")
      width: dnsRow.cellWidth
      onClicked: section.panel.setDns(provider)
    }

    DnsProviderPill {
      panel: section.panel
      provider: "Custom"
      index: 3
      tooltipText: Strings.T("DNS personalizado: definir os servidores")
      width: dnsRow.cellWidth
      onClicked: section.panel.setDns(provider)
    }
  }

  // One DNS provider pill. The cursor + current visuals come entirely from
  // CursorSurface; this component just binds them to the panel's cursor
  // state and renders the label/tooltip/click target. `provider` stays the
  // omarchy-dns key; the pill shows its pt-BR label.
  component DnsProviderPill: Button {
    id: pill
    property var panel
    required property string provider
    required property int index

    text: panel.dnsLabels[provider] || provider
    fontSize: Style.font.bodySmall
    foreground: Anatomy.text
    fontFamily: Anatomy.mono
    horizontalPadding: Style.space(2)
    verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
    bordered: true

    // Map the panel's domain semantics onto Button's structural props:
    // `current DNS` is the pill's `active` fill; the keyboard cursor lights
    // up `hasCursor`.
    active: panel.dnsProvider === provider
    hasCursor: panel.cursorActive && panel.focusSection === "dns" && panel.dnsIndex === index

    onHovered: function(isHovered) {
      if (!isHovered) return
      panel.cursorActive = true
      panel.focusSection = "dns"
      panel.dnsIndex = pill.index
    }
  }
}

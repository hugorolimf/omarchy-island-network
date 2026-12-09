#!/bin/sh
# Everything the open panel reads, in one call. Read-only: nothing here
# changes a setting or asks for a scan (--rescan no reads the cache the
# panel's own scanner keeps warm).
#   status.sh link WIFI_IF   every tick: route, traffic, the Wi-Fi link, pings
#   status.sh full WIFI_IF   on events: also the saved profile, the card's
#                            bands and NetworkManager's cached scan
#   status.sh open WIFI_IF   on open: full, plus the DNS provider
# Output: `key<TAB>value` lines, and raw blocks after an `@name` line
# (`@kv` goes back to key/value lines). Parsed by Card.parseStatus.
mode=${1:-link}
wifi=$2
probe=1.1.1.1
export LC_ALL=C
set -f

tmp=$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/island-network.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT
# Closing the panel stops a read in flight; leave nothing behind.
trap 'exit 143' INT TERM

# The route to the internet: device, gateway and source address.
iface= gw= src=
set -- $(ip -o route get "$probe" 2>/dev/null)
while [ $# -gt 0 ]; do
  case $1 in
    dev) iface=$2; shift ;;
    via) gw=$2; shift ;;
    src) src=$2; shift ;;
  esac
  shift
done

# Both pings run while the rest is read; one second at most.
ping_ms() {
  ping -n -c 1 -W 1 "$1" 2>/dev/null | sed -n 's/.*time[=<]\([0-9.]*\).*/\1/p'
}
if [ -n "$iface" ] && command -v ping >/dev/null 2>&1; then
  pinging=1
  [ -n "$gw" ] && ping_ms "$gw" >"$tmp/router" &
  ping_ms "$probe" >"$tmp/internet" &
fi

value() { v=; [ -r "$1" ] && read -r v <"$1" 2>/dev/null; printf '%s' "$v"; }

if [ -n "$iface" ]; then
  sys=/sys/class/net/$iface
  printf 'iface\t%s\nip\t%s\ngateway\t%s\n' "$iface" "$src" "$gw"
  printf 'rx_bytes\t%s\ntx_bytes\t%s\n' "$(value "$sys/statistics/rx_bytes")" "$(value "$sys/statistics/tx_bytes")"
  if [ -d "$sys/wireless" ]; then
    printf 'type\twifi\n'
  else
    printf 'type\tethernet\nspeed\t%s\nduplex\t%s\n' "$(value "$sys/speed")" "$(value "$sys/duplex")"
  fi
fi

if [ -n "$wifi" ] && [ -d "/sys/class/net/$wifi" ] && command -v iw >/dev/null 2>&1; then
  echo @link
  iw dev "$wifi" link 2>/dev/null
  echo @info
  iw dev "$wifi" info 2>/dev/null
  echo @powersave
  iw dev "$wifi" get power_save 2>/dev/null
  if [ "$mode" != link ]; then
    echo @profile
    uuid=$(nmcli -t -g GENERAL.CON-UUID device show "$wifi" 2>/dev/null)
    if [ -n "$uuid" ]; then
      printf 'uuid\t%s\n' "$uuid"
      nmcli -e no -g 802-11-wireless.band,802-11-wireless.powersave connection show uuid "$uuid" 2>/dev/null |
        { read -r band; read -r powersave; printf 'band\t%s\npowersave\t%s\n' "$band" "$powersave"; }
    fi
    echo @caps
    nmcli -t -f WIFI-PROPERTIES device show "$wifi" 2>/dev/null
    echo @scan
    nmcli -t -e yes -f FREQ,SIGNAL,SSID device wifi list ifname "$wifi" --rescan no 2>/dev/null
  fi
fi

if [ "$mode" = open ]; then
  echo @dns
  omarchy-dns 2>/dev/null
fi

echo @kv
if [ -n "$pinging" ]; then
  wait
  [ -n "$gw" ] && printf 'router_ping_ms\t%s\n' "$(value "$tmp/router")"
  printf 'internet_ping_ms\t%s\n' "$(value "$tmp/internet")"
fi

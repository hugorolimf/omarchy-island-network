#!/bin/sh
# Prints the saved passphrase (WPA PSK, or WEP key 0) of Wi-Fi SSID $1, the
# active profile first. Goes to stdout only; nothing is logged.
# Exit 1: no saved profile for that SSID holds a readable secret (none saved,
# kept by a keyring agent, or NetworkManager refused to hand it over).
ssid=$1
[ -n "$ssid" ] || exit 2
export LC_ALL=C

uuids=$(nmcli -t -f UUID,TYPE,ACTIVE connection show 2>/dev/null |
  awk -F: '$2 == "802-11-wireless" { print ($3 == "yes" ? 0 : 1) " " $1 }' |
  sort -n | cut -d' ' -f2)

for u in $uuids; do
  [ "$(nmcli -e no -g 802-11-wireless.ssid connection show "$u" 2>/dev/null)" = "$ssid" ] || continue
  secret=$(nmcli -e no -s -g 802-11-wireless-security.psk connection show "$u" 2>/dev/null)
  [ -n "$secret" ] || secret=$(nmcli -e no -s -g 802-11-wireless-security.wep-key0 connection show "$u" 2>/dev/null)
  if [ -n "$secret" ]; then
    printf '%s' "$secret"
    exit 0
  fi
done
exit 1

#!/bin/sh
# Pins the active Wi-Fi connection to a band (auto | 2.4 | 5 | 6).
#
# omarchy-network-band does the work, but it refuses a band missing from
# NetworkManager's scan cache at that instant, and a weak 5 GHz radio drops in
# and out of it. The panel offers bands it heard in the last few minutes, so
# when the command refuses one we pin it the same way it would: set the band,
# reconnect, and put the previous setting back if the radio can't come up.
band=$1
err=$(omarchy-network-band "$band" 2>&1 >/dev/null) && exit 0
case $err in *"not available"*) ;; *) echo "$err" >&2; exit 1 ;; esac

case $band in
  2.4) nm=bg ;;
  5) nm=a ;;
  6) nm=6GHz ;;
  *) exit 1 ;;
esac

dev=$(nmcli -t -f DEVICE,TYPE,STATE device | awk -F: '$2 == "wifi" && $3 == "connected" { print $1; exit }')
[ -n "$dev" ] || exit 1
uuid=$(nmcli -g GENERAL.CON-UUID device show "$dev")
[ -n "$uuid" ] || exit 1
previous=$(nmcli -g 802-11-wireless.band connection show "$uuid")

nmcli connection modify "$uuid" 802-11-wireless.band "$nm" >/dev/null || exit 1
nmcli connection up "$uuid" >/dev/null 2>&1 && exit 0

nmcli connection modify "$uuid" 802-11-wireless.band "$previous" >/dev/null
nmcli connection up "$uuid" >/dev/null 2>&1
echo "Error: could not connect on ${band}GHz; reverted to previous band." >&2
exit 1

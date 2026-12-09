#!/bin/sh
# Turns Wi-Fi power saving on or off for one saved connection, the way
# NetworkManager keeps it: the profile's 802-11-wireless.powersave
# (3 = on, 2 = off). Run only when the user clicks the switch.
#   power-save.sh DEVICE UUID on|off
# The live link takes it through `nmcli device reapply`; when NetworkManager
# can't reapply it there, the connection is brought up again (a short
# reconnect). Polkit allows both for the logged-in user, no sudo.
dev=$1
uuid=$2
case $3 in
  on) value=3 ;;
  off) value=2 ;;
  *) exit 2 ;;
esac
[ -n "$dev" ] && [ -n "$uuid" ] || exit 2
export LC_ALL=C

nmcli connection modify uuid "$uuid" 802-11-wireless.powersave "$value" >/dev/null || exit 1
if nmcli device reapply "$dev" >/dev/null 2>&1; then
  case $(iw dev "$dev" get power_save 2>/dev/null) in
    *": $3") exit 0 ;;
  esac
fi
nmcli connection up uuid "$uuid" >/dev/null 2>&1

#!/bin/sh
# Signal readout for the panel: the Wi-Fi link as `iw` reports it, then a
# "--" line, then NetworkManager's cached scan (terse FREQ:SIGNAL:SSID).
# --rescan no reads the cache the panel's own scanner keeps warm; forcing a
# scan here would stall every poll.
dev=$(iw dev 2>/dev/null | awk '/Interface/ { print $2; exit }')
[ -n "$dev" ] || exit 0
iw dev "$dev" link 2>/dev/null
echo --
nmcli -t -f FREQ,SIGNAL,SSID device wifi list ifname "$dev" --rescan no 2>/dev/null

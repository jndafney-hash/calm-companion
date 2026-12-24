#!/bin/sh
# Calm Companion for Linux handhelds on custom firmware (muOS, CrossMix,
# Knulli…): Trimui Brick, Anbernic RG35XX and friends. Experimental.
#
# Put this file in the firmware's apps/ports folder and run it from the
# Apps menu. It writes this device's report (PROTOCOL.md) and serves it
# on your Wi-Fi with busybox httpd until you run it again or restart.
# Pairing: open CalmCompanion/pairing.txt (on the SD card) or read the
# line it prints, and enter it in Calm Tasks.

HERE="$(cd "$(dirname "$0")" && pwd)"
DATA="$HERE/CalmCompanion"
PORT=47823
mkdir -p "$DATA"

# Token and device id: made once, kept on the SD card.
if [ ! -s "$DATA/token" ]; then
  head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n' > "$DATA/token"
fi
if [ ! -s "$DATA/id" ]; then
  head -c 8 /dev/urandom | od -An -tx1 | tr -d ' \n' > "$DATA/id"
fi
TOKEN="$(cat "$DATA/token")"
ID="$(cat "$DATA/id")"
NAME="$(cat "$DATA/name" 2>/dev/null || hostname)"

json_str() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }

OS="$(. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-${NAME:-Linux}}")"
[ -f /opt/muos/config/version.txt ] && OS="muOS $(head -n1 /opt/muos/config/version.txt)"
CPU="$(grep -m1 -E '^(model name|Hardware)' /proc/cpuinfo | cut -d: -f2- | sed 's/^ *//')"
[ -z "$CPU" ] && CPU="$(uname -m)"
RAM=$(( $(grep MemTotal /proc/meminfo | awk '{print $2}') / 1024 ))
BAT="$(cat /sys/class/power_supply/*/capacity 2>/dev/null | head -n1)"

# Storage: the SD cards and internal storage.
STORAGE=""
for M in /mnt/mmc /mnt/sdcard /mnt/SDCARD /mnt/union /mnt/sdcard2; do
  [ -d "$M" ] || continue
  set -- $(df -k "$M" 2>/dev/null | tail -n1)
  [ -n "$2" ] || continue
  STORAGE="$STORAGE{\"mount\":\"$M\",\"totalMb\":$(( $2 / 1024 )),\"freeMb\":$(( $4 / 1024 ))},"
done

# ROMs: one entry per system folder.
ROMS=""
for R in /mnt/mmc/ROMS /mnt/sdcard/ROMS /mnt/SDCARD/Roms /mnt/SDCARD/ROMS /mnt/sdcard/Roms; do
  [ -d "$R" ] || continue
  for S in "$R"/*/; do
    [ -d "$S" ] || continue
    SYS="$(basename "$S" | tr 'A-Z' 'a-z')"
    N=$(find "$S" -maxdepth 3 -type f ! -name '.*' ! -iname '*.png' ! -iname '*.jpg' ! -iname '*.txt' ! -iname '*.xml' ! -iname '*.srm' ! -iname '*.sav' ! -iname '*.db' | wc -l)
    [ "$N" -gt 0 ] || continue
    KB=$(du -sk "$S" 2>/dev/null | cut -f1)
    ROMS="$ROMS{\"system\":\"$(json_str "$SYS")\",\"folder\":\"$(json_str "$S")\",\"count\":$N,\"sizeMb\":$(( ${KB:-0} / 1024 ))},"
  done
done

WWW="$DATA/www"
mkdir -p "$WWW/$TOKEN/v1" "$WWW/v1"
NOW="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
cat > "$WWW/$TOKEN/v1/report" <<JSON
{"protocol":1,"at":"$NOW","deviceId":"$ID","name":"$(json_str "$NAME")","kind":"handheld","os":"$(json_str "$OS")","cpu":"$(json_str "$CPU")","ramMb":$RAM,"storage":[${STORAGE%,}],$( [ -n "$BAT" ] && printf '"battery":{"percent":%s},' "$BAT" )"apps":[],"games":[],"roms":[${ROMS%,}]}
JSON
printf '{"protocol":1,"app":"calm-companion","name":"%s","kind":"handheld"}' "$(json_str "$NAME")" > "$WWW/v1/hello"

IP="$(ip -4 addr 2>/dev/null | awk '/inet / && $2 !~ /^127/ {sub(/\/.*/,"",$2); print $2; exit}')"
LINK="calmcompanion://pair?v=1&h=$IP&p=$PORT&t=$TOKEN&n=$NAME"
echo "$LINK" > "$DATA/pairing.txt"

# (Re)start the server.
pkill -f "httpd -p $PORT" 2>/dev/null
busybox httpd -p "$PORT" -h "$WWW"
echo "Calm Companion is sharing this device on $IP:$PORT"
echo "Pairing link saved to $DATA/pairing.txt"
sleep 3

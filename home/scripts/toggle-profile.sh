#!/bin/bash
PROFILES=("power-saver" "balanced" "performance")
CURRENT=$(powerprofilesctl get)

for i in "${!PROFILES[@]}"; do
    if [[ "${PROFILES[$i]}" == "$CURRENT" ]]; then
        NEXT="${PROFILES[$(( (i + 1) % ${#PROFILES[@]} ))]}"
        powerprofilesctl set "$NEXT"
        notify-send "Power Profile" "Switched to: $NEXT" -t 2000
        break
    fi
done


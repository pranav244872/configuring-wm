#!/bin/sh
# Brightness control with a 1% floor.
#   brightness.sh up|down [step%]   step by 5% (default), never below 1%
#   brightness.sh set <percent>     absolute value, clamped to 1..100

set -eu

floor=1
resume=5

raw=$(brightnessctl get) || exit 1
max=$(cat /sys/class/backlight/*/max_brightness 2>/dev/null | head -1)
[ -n "$max" ] || exit 1

pct=$(( (raw * 100 + max / 2) / max ))

case ${1:-} in
up | down)
    dir=$1
    step=${2:-5}
    case $dir in
    up)
        if [ "$pct" -le "$floor" ] && [ "$step" -eq "$resume" ]; then
            target=$resume
        else
            target=$(( pct + step ))
        fi
        ;;
    down)
        target=$(( pct - step ))
        if [ "$target" -lt "$floor" ]; then
            target=$floor
        fi
        ;;
    esac
    ;;
set)
    target=${2:-}
    if [ -z "$target" ] || ! [ "$target" -eq "$target" ] 2>/dev/null; then
        echo "usage: $0 up|down [step%] | $0 set <percent>" >&2
        exit 2
    fi
    if [ "$target" -lt "$floor" ]; then
        target=$floor
    fi
    ;;
*)
    echo "usage: $0 up|down [step%] | $0 set <percent>" >&2
    exit 2
    ;;
esac

if [ "$target" -gt 100 ]; then
    target=100
fi

brightnessctl set "${target}%" >/dev/null
echo "$target"

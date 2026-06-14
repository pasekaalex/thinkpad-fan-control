#!/usr/bin/env bash
# Waybar fan widget (added 2026-06-11) — status display + click actions.
# Privileged actions go through /usr/local/bin/fanctl (passwordless sudo,
# see /etc/sudoers.d/fanctl). Modes: preset (thinkfan rev-5 curve) / manual
# level / MAX (disengaged) / EC auto.
FAN=/proc/acpi/ibm/fan

ctl() { sudo -n /usr/local/bin/fanctl "$@" >/dev/null 2>&1; pkill -RTMIN+9 waybar; }

temp() {
  local h
  for h in /sys/class/hwmon/hwmon*; do
    [[ $(<"$h/name") == k10temp ]] && { echo $(( $(<"$h/temp1_input") / 1000 )); return; }
  done
  echo "?"
}
level() { awk '/^level/{print $2}' "$FAN"; }
rpm()   { awk '/^speed/{print $2}' "$FAN"; }

case "${1:-status}" in
  status)
    t=$(temp); l=$(level); r=$(rpm)
    if systemctl is-active --quiet thinkfan; then
      mode=preset; text="󰈐 ${r}"
    elif [[ $l == disengaged || $l == full-speed ]]; then
      mode=max; text="󰈐 MAX"
    elif [[ $l == auto ]]; then
      mode=auto; text="󰈐 AUTO"
    else
      mode=manual; text="󰈐 L${l}"
    fi
    printf '{"text":"%s","tooltip":"Fan: %s · level %s · %s rpm · CPU %s°C\\nLMB: MAX blast · RMB: preset curve\\nMMB: EC auto · scroll: manual level","class":"%s"}\n' \
      "$text" "$mode" "$l" "$r" "$t" "$mode"
    ;;
  preset|max|auto) ctl "$1" ;;
  up|down)
    l=$(level)
    case $l in
      auto) c=4 ;;
      disengaged|full-speed) c=7 ;;
      *) c=$l ;;
    esac
    if [[ $1 == up ]]; then n=$((c+1)); else n=$((c-1)); fi
    (( n > 7 )) && n=7
    (( n < 0 )) && n=0
    ctl level "$n"
    ;;
esac

#!/bin/bash
# GPU-reactive fan control for houston: nct6776 pwm2 (GPU fan) and pwm3 (M10 10k fan) follow the hottest GPU.
# Temperatures: nvidia_rs dies (gm107_temp sysfs), nvidia_rs P100s (nvidia-smi-auto) and, when the stock driver has cards, nvidia-smi.
# Curve: <=40 C -> 70/255, >=75 C -> 255, linear between. No readable temperature -> 255 (fail safe).
HWMON=$(for d in /sys/class/hwmon/hwmon*; do [ "$(cat $d/name)" = "nct6776" ] && echo "$d"; done)
[ -n "$HWMON" ] || { echo "nct6776 not found"; exit 1; }
PWMS="2 3"
for p in $PWMS; do echo 1 > "$HWMON/pwm${p}_enable"; done
trap 'for p in $PWMS; do echo 255 > "$HWMON/pwm$p"; done; exit 0' TERM INT
last=""
while true; do
  T=0
  for f in /sys/bus/pci/drivers/nvidia_rs/0000:*/gm107_temp; do
    [ -r "$f" ] || continue
    t=$(cut -d" " -f1 "$f" 2>/dev/null)
    [[ "$t" =~ ^[0-9]+$ ]] && [ "$t" -gt 0 ] && [ "$t" -le 125 ] && [ "$t" -gt "$T" ] && T=$t
  done
  if command -v nvidia-smi >/dev/null && grep -q "^nvidia " /proc/modules; then
    for t in $(timeout 5 nvidia-smi --query-gpu=temperature.gpu --format=csv,noheader,nounits 2>/dev/null); do
      [[ "$t" =~ ^[0-9]+$ ]] && [ "$t" -gt 0 ] && [ "$t" -le 125 ] && [ "$t" -gt "$T" ] && T=$t
    done
  fi
  if [ -d /sys/module/nvidia_rs ] && [ -x /usr/local/bin/nvidia-smi-auto ]; then
    for t in $(timeout 15 /usr/local/bin/nvidia-smi-auto --query-gpu=temperature.gpu --format=csv,noheader,nounits 2>/dev/null); do
      [[ "$t" =~ ^[0-9]+$ ]] && [ "$t" -gt 0 ] && [ "$t" -le 125 ] && [ "$t" -gt "$T" ] && T=$t
    done
  fi
  if [ "$T" -eq 0 ]; then SPEED=255
  elif [ "$T" -le 40 ]; then SPEED=70
  elif [ "$T" -ge 75 ]; then SPEED=255
  else SPEED=$(( 70 + (T - 40) * (255 - 70) / (75 - 40) )); fi
  for p in $PWMS; do echo "$SPEED" > "$HWMON/pwm$p"; done
  [ "$SPEED" != "$last" ] && echo "hottest ${T} C -> pwm $SPEED" && last=$SPEED
  sleep 5
done

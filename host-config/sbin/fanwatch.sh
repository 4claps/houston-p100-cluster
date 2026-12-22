#!/bin/bash
HWMON=$(for d in /sys/class/hwmon/hwmon*; do
  [ "$(cat $d/name)" = "nct6776" ] && echo "$d"
done)

while true; do
  clear
  echo "$(date +%T)  GPU temp, power, SM clock: $(nvidia-smi --query-gpu=temperature.gpu,power.draw,clocks.sm --format=csv,noheader)"
  echo
  printf "%-6s %8s %6s %8s\n" FAN RPM PWM ENABLE
  for n in 1 2 3 4 5; do
    printf "fan%-3s %8s %6s %8s\n" "$n" \
      "$(cat $HWMON/fan${n}_input 2>/dev/null || echo -)" \
      "$(cat $HWMON/pwm${n} 2>/dev/null || echo -)" \
      "$(cat $HWMON/pwm${n}_enable 2>/dev/null || echo -)"
  done
  sleep 1
done

#!/bin/bash
# /usr/local/sbin/p100-rs-boot.sh : move houston's GPUs to nvidia_rs (combined build, branch
# m10-p100-combined): the two P100s (gp100-int15 + VBIOS-built PMU tables + houston ladders) and
# the Tesla M10's four dies. Each M10 die is first started by the stock driver on its own (bind,
# nvidia-smi -L, unbind): nvidia_rs cannot start a cold GM107 yet. A die that fails that step is
# left out; any failed P100 check leaves/restores stock on every GPU.
# Module: /opt/nvidia-rs/<kernel>/nvidia_rs.ko. Previous P100-only script: p100-rs-boot.sh.bak-20261219.
# Rollback: systemctl disable p100-rs.
set -u
KO=/opt/nvidia-rs/$(uname -r)/nvidia_rs.ko
P100="0000:01:00.0 0000:02:00.0"
# Tesla M10 dies by PCI ID, never by address: without the M10 other devices get buses 05-08
# (2026-12-21: this script unbound the ASM1061 SATA and ASM1042 USB controllers there).
M10_ALL=$(lspci -Dn -d 10de:13bd | cut -d" " -f1 | tr "\n" " ")
PARAMS="runtime_engines=1 driver_version=580.178.04 gp100_vram_reserve=3 gp100_cilp=1 gp100_util=1 gp100_pmu_idle_s=60 gm107_mclk=1"
say(){ echo "p100-rs: $*"; }
drv(){ basename "$(readlink /sys/bus/pci/devices/$1/driver 2>/dev/null)" 2>/dev/null; }
M10=""; for b in $M10_ALL; do [ -e /sys/bus/pci/devices/$b ] && M10="$M10 $b"; done
ALL="$P100 $M10"
for b in $P100; do [ "$(cat /sys/bus/pci/devices/$b/vendor 2>/dev/null):$(cat /sys/bus/pci/devices/$b/device 2>/dev/null)" = "0x10de:0x15f8" ] || { say "$b is not a Tesla P100: nothing changed"; exit 0; }; done
stock(){ say "staying on stock: $*"; for b in $ALL; do echo > /sys/bus/pci/devices/$b/driver_override 2>/dev/null; done
  grep -q "^nvidia_rs " /proc/modules && rmmod nvidia_rs 2>/dev/null
  modprobe nvidia; for b in $ALL; do [ -e /sys/bus/pci/devices/$b/driver ] || echo $b > /sys/bus/pci/drivers/nvidia/bind; done
  modprobe nvidia_uvm; exit 0; }
rmstock(){ for m in nvidia_drm nvidia_modeset nvidia_uvm nvidia; do
  grep -q "^$m " /proc/modules || continue
  i=0; until rmmod $m 2>/dev/null; do i=$((i+1)); [ $i -ge 60 ] && stock "rmmod $m failed (users: $(fuser /dev/nvidia* 2>/dev/null))"; sleep 1; done
done; }
grep -q "^nvidia_rs " /proc/modules && { say "already loaded"; exit 0; }
[ -f "$KO" ] || stock "no module for kernel $(uname -r)"
[ "$(modinfo -F vermagic $KO | cut -d' ' -f1)" = "$(uname -r)" ] || stock "vermagic mismatch"
for f in gp100-replay-01.bin gp100-replay-02.bin 580.178.04/gp100.fw 580.178.04/gm20x.fw; do [ -f /lib/firmware/nvidia-rs/$f ] || stock "missing firmware $f"; done
# Loading stock below fires nvidia-cdi-refresh.path, whose nvidia-ctk opens the driver through NVML
# and then blocks the rmmod (boot of 2026-12-19). Keep it and persistenced off while we switch.
systemctl stop nvidia-cdi-refresh.path nvidia-cdi-refresh.service nvidia-persistenced 2>/dev/null
for b in $ALL; do d=/sys/bus/pci/devices/$b; [ -e $d/driver ] && echo $b > $d/driver/unbind; echo nvidia_rs > $d/driver_override; done
rmstock
# M10: stock starts each die alone (the stock oops was only seen with several dies opened together).
WARM=""
for b in $M10; do
  echo nvidia > /sys/bus/pci/devices/$b/driver_override
  grep -q "^nvidia " /proc/modules || modprobe nvidia || stock "modprobe nvidia (M10 warm) failed"
  [ "$(drv $b)" = nvidia ] || echo $b > /sys/bus/pci/drivers/nvidia/bind
  out=$(timeout 90 nvidia-smi -L 2>&1); rc=$?
  [ "$(drv $b)" = nvidia ] && timeout 60 sh -c "echo $b > /sys/bus/pci/drivers/nvidia/unbind"
  echo nvidia_rs > /sys/bus/pci/devices/$b/driver_override
  if [ $rc = 0 ] && echo "$out" | grep -q "Tesla M10"; then WARM="$WARM $b"; say "M10 $b started by stock"
  else say "M10 $b left out: stock start failed rc=$rc"; fi
done
rmstock
# Safety gate: the eight BAR0 words that predicted ACR pass/fail on 12 cards (nvdriver #141).
for b in $P100; do
  d=/sys/bus/pci/devices/$b; echo 1 > $d/enable
  w=$(python3 - $d/resource0 <<'P'
import mmap,os,struct,sys
f=os.open(sys.argv[1],os.O_RDONLY|os.O_SYNC); m=mmap.mmap(f,0x22000,mmap.MAP_SHARED,mmap.PROT_READ)
r=lambda o: struct.unpack_from('<I',m,o)[0]
print(' '.join('%x'%r(o) for o in (0x21254,0x21258,0x212a0,0x212a4,0x21e88,0x21e90,0x21f00,0x21f04)), '%08x'%r(0))
P
)
  echo 0 > $d/enable; say "bar0 $b $w"
  [ "$w" = "1 2 2 2 0 0 1 0 130000a1" ] || stock "ACR gate pattern on $b"
done
LIST=$(echo $P100 $WARM | tr ' ' ',')
insmod $KO pci_target=$LIST $PARAMS || stock "insmod failed"
sleep 5
for b in $ALL; do say "$b driver=$(drv $b)"; done
# No power limit: board power is not readable on these cards yet (host I2C blocked; PMU PMGR halted
# card 01 on 2026-12-17), and gp100_pwr_cap needs a reading.
say done

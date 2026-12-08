#!/bin/sh
# Makes the uinput rule of E.D.N.A. take effect without a reboot. Nothing
# here may fail the installation: containers have no udev and no modules.
modprobe uinput 2>/dev/null || true
if command -v udevadm >/dev/null 2>&1; then
  udevadm control --reload-rules 2>/dev/null || true
  udevadm trigger --subsystem-match=misc --sysname-match=uinput 2>/dev/null || true
fi
exit 0

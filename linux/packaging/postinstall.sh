#!/bin/sh
# Makes the udev rules of E.D.N.A. (uinput, the X52) take effect without a
# reboot or replugging. Nothing
# here may fail the installation: containers have no udev and no modules.
modprobe uinput 2>/dev/null || true
if command -v udevadm >/dev/null 2>&1; then
  udevadm control --reload-rules 2>/dev/null || true
  udevadm trigger --subsystem-match=misc --sysname-match=uinput 2>/dev/null || true
  udevadm trigger --subsystem-match=usb --attr-match=idVendor=06a3 2>/dev/null || true
fi
exit 0

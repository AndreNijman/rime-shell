#!/usr/bin/env python3
"""fake-power.py: a laptop battery at 68 %, discharging, with headphones, a
keyboard and a mouse beside it, as UPower shows them. On DBUS_SYSTEM_BUS_ADDRESS,
which must be a private bus. For the battery panel's tests and pictures."""
import os
import dbus, dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

if "DBUS_SYSTEM_BUS_ADDRESS" not in os.environ:
    raise SystemExit("fake-power.py: only on a private bus")
PROPS = "org.freedesktop.DBus.Properties"
UP = "org.freedesktop.UPower"
D = "org.freedesktop.UPower.Device"
DISPLAY = "/org/freedesktop/UPower/devices/DisplayDevice"


class Props(dbus.service.Object):
    def __init__(self, bus, path, props):
        super().__init__(bus, path)
        self.props = props

    @dbus.service.method(PROPS, in_signature="ss", out_signature="v")
    def Get(self, iface, name):
        return self.props[iface][name]

    @dbus.service.method(PROPS, in_signature="s", out_signature="a{sv}")
    def GetAll(self, iface):
        return self.props.get(iface, {})

    @dbus.service.signal(PROPS, signature="sa{sv}as")
    def PropertiesChanged(self, iface, changed, gone):
        pass


DBusGMainLoop(set_as_default=True)
bus = dbus.SystemBus()
def dev(kind, model, pct, supply, state, rate=0.0, empty=0):
    return {D: {"NativePath": "", "Vendor": "", "Model": model, "Serial": "", "UpdateTime": dbus.UInt64(1), "Type": dbus.UInt32(kind), "PowerSupply": supply, "HasHistory": False, "HasStatistics": False,
      "Online": False, "Energy": 40.0, "EnergyEmpty": 0.0, "EnergyFull": 60.0, "EnergyFullDesign": 70.0, "EnergyRate": rate, "Voltage": 12.0, "ChargeCycles": dbus.Int32(1), "Luminosity": 0.0, "TimeToEmpty": dbus.Int64(empty), "TimeToFull": dbus.Int64(0),
      "Percentage": float(pct), "Temperature": 0.0, "IsPresent": True, "State": dbus.UInt32(state), "IsRechargeable": True, "Capacity": 90.0, "Technology": dbus.UInt32(1), "WarningLevel": dbus.UInt32(1), "BatteryLevel": dbus.UInt32(1), "IconName": "battery"}}
B = "/org/freedesktop/UPower/devices/"
objs = {DISPLAY: dev(2, "", 68, True, 2, 9.2, 13200), B + "battery_BAT0": dev(2, "BAT", 68, True, 2, 9.2, 13200), B + "headset": dev(17, "Headphones", 80, False, 2), B + "keyboard": dev(6, "Keyboard K3", 64, False, 2), B + "mouse": dev(5, "MX Master", 12, False, 2)}
keep = [Props(bus, p, v) for p, v in objs.items()]
class Up(Props):
    @dbus.service.method(UP, out_signature="ao")
    def EnumerateDevices(self): return [dbus.ObjectPath(p) for p in objs if p != DISPLAY]
    @dbus.service.method(UP, out_signature="o")
    def GetDisplayDevice(self): return dbus.ObjectPath(DISPLAY)
up = Up(bus, "/org/freedesktop/UPower", {UP: {"OnBattery": True, "LidIsClosed": False, "LidIsPresent": True, "DaemonVersion": "1"}})
name = dbus.service.BusName(UP, bus)
GLib.MainLoop().run()

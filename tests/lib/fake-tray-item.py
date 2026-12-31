#!/usr/bin/env python3
# ─────────────────────────────────────────────────────────────────────────────
#  fake-tray-item.py — one StatusNotifierItem with a small DBusMenu, for the
#  headless harness (tests/run-traymenu-keys-test.sh).
#
#  ONLY ever run on a private session bus (dbus-run-session). On the desktop's
#  bus it would register in the real tray; the caller refuses unless
#  RIME_CAPTURE_BUS=private, and this refuses too.
#
#  The menu is First / Second / — / Third. A row that is chosen prints
#  `CLICKED <label>` on stdout, so the caller can tell which one the keyboard
#  activated.
#
#  FAKE_TRAY=full is an app with more to it, for tests/run-tray-panel-test.sh:
#  a click of its own (ACTIVATED, SECOND, SCROLLED <n>), and a menu with check
#  marks, radio dots, a disabled entry, an icon and menus inside menus. SIGUSR1
#  takes the inner menu away; ending the program takes the item away.
#  FAKE_TRAY_NAME is what it is called.
# ─────────────────────────────────────────────────────────────────────────────
import os, signal, sys, time
import gi
gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib

if os.environ.get("RIME_CAPTURE_BUS") != "private":
    sys.exit("fake-tray-item: refusing — RIME_CAPTURE_BUS=private (a dbus-run-session bus) is required")

ITEM_XML = """
<node><interface name="org.kde.StatusNotifierItem">
  <property name="Category" type="s" access="read"/>
  <property name="Id" type="s" access="read"/>
  <property name="Title" type="s" access="read"/>
  <property name="Status" type="s" access="read"/>
  <property name="IconName" type="s" access="read"/>
  <property name="ItemIsMenu" type="b" access="read"/>
  <property name="Menu" type="o" access="read"/>
  <method name="Activate"><arg type="i" direction="in"/><arg type="i" direction="in"/></method>
  <method name="SecondaryActivate"><arg type="i" direction="in"/><arg type="i" direction="in"/></method>
  <method name="Scroll"><arg type="i" direction="in"/><arg type="s" direction="in"/></method>
  <method name="ContextMenu"><arg type="i" direction="in"/><arg type="i" direction="in"/></method>
</interface></node>"""

MENU_XML = """
<node><interface name="com.canonical.dbusmenu">
  <property name="Version" type="u" access="read"/>
  <property name="Status" type="s" access="read"/>
  <method name="GetLayout">
    <arg type="i" direction="in"/><arg type="i" direction="in"/><arg type="as" direction="in"/>
    <arg type="u" direction="out"/><arg type="(ia{sv}av)" direction="out"/>
  </method>
  <method name="GetGroupProperties">
    <arg type="ai" direction="in"/><arg type="as" direction="in"/>
    <arg type="a(ia{sv})" direction="out"/>
  </method>
  <method name="GetProperty">
    <arg type="i" direction="in"/><arg type="s" direction="in"/><arg type="v" direction="out"/>
  </method>
  <method name="Event">
    <arg type="i" direction="in"/><arg type="s" direction="in"/><arg type="v" direction="in"/><arg type="u" direction="in"/>
  </method>
  <method name="EventGroup">
    <arg type="a(isvu)" direction="in"/><arg type="ai" direction="out"/>
  </method>
  <method name="AboutToShow"><arg type="i" direction="in"/><arg type="b" direction="out"/></method>
  <method name="AboutToShowGroup">
    <arg type="ai" direction="in"/><arg type="ai" direction="out"/><arg type="ai" direction="out"/>
  </method>
  <signal name="LayoutUpdated"><arg type="u"/><arg type="i"/></signal>
</interface></node>"""

ROWS = [(1, "First", False), (2, "Second", False), (3, "", True), (4, "Third", False)]

FULL = os.environ.get("FAKE_TRAY") == "full"
NAME = os.environ.get("FAKE_TRAY_NAME", "Fake tray item")

# id: (label, properties, children)
MORE = {
    0: ("", {}, [10, 11, 12, 13, 14, 15, 16]),
    10: ("Open", {"icon-name": "rime-test"}, []),
    11: ("Notifications", {"toggle-type": "checkmark", "toggle-state": 1}, []),
    12: ("Updating", {"enabled": False}, []),
    13: ("", {"type": "separator"}, []),
    14: ("Status", {"children-display": "submenu"}, [20, 21, 22]),
    15: ("Start with the computer", {"toggle-type": "checkmark", "toggle-state": 0}, []),
    16: ("Quit", {"icon-name": "no-such-icon"}, []),
    20: ("Online", {"toggle-type": "radio", "toggle-state": 1}, []),
    21: ("Away", {"toggle-type": "radio", "toggle-state": 0}, []),
    22: ("More", {"children-display": "submenu"}, [30]),
    30: ("Invisible", {}, []),
}
revision = 1

def variant(v):
    return GLib.Variant("b", v) if isinstance(v, bool) else GLib.Variant("i", v) if isinstance(v, int) else GLib.Variant("s", v)

def more_props(i):
    label, extra, _ = MORE[i]
    out = {"visible": variant(True), "enabled": variant(True)}
    if label:
        out["label"] = variant(label)
    out.update({k: variant(v) for k, v in extra.items()})
    return out

def more_tree(i, depth):
    kids = [] if depth == 0 else [GLib.Variant("(ia{sv}av)", more_tree(c, depth - 1)) for c in MORE[i][2]]
    return (i, more_props(i), kids)

def label_of(i):
    if FULL:
        return MORE[i][0] if i in MORE else "?"
    return next((l for j, l, s in ROWS if j == i), "?")

def props(label, sep):
    if sep:
        return {"type": GLib.Variant("s", "separator"), "visible": GLib.Variant("b", True)}
    return {"label": GLib.Variant("s", label), "enabled": GLib.Variant("b", True),
            "visible": GLib.Variant("b", True)}

def layout(parent=0, depth=-1):
    if FULL:
        return (revision, more_tree(parent if parent in MORE else 0, depth))
    kids = [GLib.Variant("(ia{sv}av)", (i, props(l, s), [])) for i, l, s in ROWS]
    return (1, (0, {"children-display": GLib.Variant("s", "submenu")}, kids))

def on_item_call(conn, sender, path, iface, method, params, inv):
    said = {"Activate": "ACTIVATED", "SecondaryActivate": "SECOND", "Scroll": "SCROLLED"}.get(method)
    if said and FULL:
        print(said + (f" {params.unpack()[0]}" if method == "Scroll" else ""), flush=True)
    inv.return_value(None)

def on_item_prop(conn, sender, path, iface, prop):
    return {"Category": GLib.Variant("s", "ApplicationStatus"), "Id": GLib.Variant("s", "rime-fake-tray" + (f"-{os.getpid()}" if FULL else "")),
            "Title": GLib.Variant("s", NAME), "Status": GLib.Variant("s", "Active"),
            "IconName": GLib.Variant("s", "dialog-information"), "ItemIsMenu": GLib.Variant("b", not FULL),
            "Menu": GLib.Variant("o", "/Menu")}[prop]

def on_menu_call(conn, sender, path, iface, method, params, inv):
    if os.environ.get("FAKE_TRAY_TRACE"): print(f"CALL {method} {params}", flush=True)
    if method == "GetLayout":
        time.sleep(float(os.environ.get("FAKE_TRAY_WAIT", "0")))   # an app that is slow to answer
        inv.return_value(GLib.Variant("(u(ia{sv}av))", layout(*params.unpack()[:2])))
    elif method == "GetGroupProperties":
        ids = params.unpack()[0]
        out = [(i, more_props(i)) for i in MORE if not ids or i in ids] if FULL else \
              [(i, props(l, s)) for i, l, s in ROWS if not ids or i in ids]
        inv.return_value(GLib.Variant("(a(ia{sv}))", (out,)))
    elif method == "GetProperty":
        inv.return_value(GLib.Variant("(v)", (GLib.Variant("s", ""),)))
    elif method == "Event":
        i, ev, _, _ = params.unpack()
        if ev == "clicked":
            print(f"CLICKED {label_of(i)}", flush=True)
        inv.return_value(None)
    elif method == "EventGroup":
        for i, ev, _, _ in params.unpack()[0]:
            if ev == "clicked":
                print(f"CLICKED {label_of(i)}", flush=True)
        inv.return_value(GLib.Variant("(ai)", ([],)))
    elif method == "AboutToShow":
        inv.return_value(GLib.Variant("(b)", (False,)))
    elif method == "AboutToShowGroup":
        inv.return_value(GLib.Variant("(aiai)", ([], [])))
    else:
        inv.return_value(None)

def on_menu_prop(conn, sender, path, iface, prop):
    return {"Version": GLib.Variant("u", 3), "Status": GLib.Variant("s", "normal")}[prop]

bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
bus.register_object("/StatusNotifierItem", Gio.DBusNodeInfo.new_for_xml(ITEM_XML).interfaces[0],
                    on_item_call, on_item_prop, None)
bus.register_object("/Menu", Gio.DBusNodeInfo.new_for_xml(MENU_XML).interfaces[0],
                    on_menu_call, on_menu_prop, None)
name = f"org.kde.StatusNotifierItem-{os.getpid()}-1"
Gio.bus_own_name_on_connection(bus, name, Gio.BusNameOwnerFlags.NONE, None, None)

def lose_the_inner_menu():
    global revision
    MORE[0] = ("", {}, [c for c in MORE[0][2] if c != 14])
    revision += 1
    bus.emit_signal(None, "/Menu", "com.canonical.dbusmenu", "LayoutUpdated", GLib.Variant("(ui)", (revision, 0)))
    return True

if FULL:
    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGUSR1, lose_the_inner_menu)

def register():
    try:
        bus.call_sync("org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher",
                      "org.kde.StatusNotifierWatcher", "RegisterStatusNotifierItem",
                      GLib.Variant("(s)", (name,)), None, Gio.DBusCallFlags.NONE, 2000, None)
        print("REGISTERED", flush=True)
        return False
    except GLib.Error:
        return True          # the watcher (the shell) is not up yet: try again

GLib.timeout_add(500, register)
GLib.MainLoop().run()

"""Registers as a screen reader does (keys and text events) and prints what it is sent."""
import gi,sys
gi.require_version("Atspi","2.0")
from gi.repository import Atspi
Atspi.init()
def cb(e,*a): print("KEY",e.type,repr(e.event_string),e.id,flush=True); return False
l=Atspi.DeviceListener.new(cb)
for mod in (0,1): print("registered",Atspi.register_keystroke_listener(l,None,mod,(1<<Atspi.EventType.KEY_PRESSED_EVENT),Atspi.KeyListenerSyncType.NOSYNC),flush=True)
def ev(e,*a): print("EV",e.type,e.detail1,e.detail2,repr(e.any_data)[:80],flush=True)
el=Atspi.EventListener.new(ev)
for n in("object:text-changed","object:text-caret-moved"): el.register(n)
Atspi.event_main()

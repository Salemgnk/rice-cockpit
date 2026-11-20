#!/usr/bin/env python3
"""Suit la fenêtre active de KWin et l'écrit sur la sortie standard, une ligne JSON par changement.

Sous Wayland, KWin ne dit à personne quelle fenêtre est active. On lui fait donc tourner un
petit script (API de script de KWin) qui nous l'envoie en D-Bus à chaque changement : fenêtre
activée ou titre modifié. Lancé par la barre ; s'arrête avec elle.

Sortie : {"title": "...", "app": "..."}  (les deux vides quand aucune fenêtre n'est active)
         {"action": "combat"}           (raccourci Meta+C, enregistré par le même script)
"""
import ctypes
import json
import os
import signal
import sys
import tempfile

import dbus
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

NAME = "org.pochette.Fenetre"
SCRIPT = "pochette-fenetre"

KWIN_SCRIPT = r"""
// Écrit par window_watch.py (barre du rice) — envoie la fenêtre active en D-Bus.
let suivie = null;
function envoyer() {
    const w = workspace.activeWindow;
    const normale = w && !w.desktopWindow && !w.dock && !w.specialWindow;
    callDBus("%(name)s", "/", "%(name)s", "Active",
             normale ? (w.caption || "") : "", normale ? (w.resourceClass || "") : "");
}
function suivre(w) {
    // La fenêtre suivie a pu être fermée entre-temps : la déconnexion échoue alors.
    try {
        if (suivie)
            suivie.captionChanged.disconnect(envoyer);
    } catch (e) {}
    suivie = w;
    if (suivie)
        suivie.captionChanged.connect(envoyer);
    envoyer();
}
workspace.windowActivated.connect(suivre);
// Raccourcis de la barre : enregistrés ici, ils sont actifs tout de suite dans KWin.
registerShortcut("PochetteCombat", "Barre : mode combat", "Meta+C", function () {
    callDBus("%(name)s", "/", "%(name)s", "Action", "combat");
});
registerShortcut("PochetteChecklist", "Barre : check-list des raccourcis", "Meta+H", function () {
    callDBus("%(name)s", "/", "%(name)s", "Action", "checklist");
});
registerShortcut("PochetteLyrics", "Boîte à paroles : afficher ou masquer", "Meta+Shift+P", function () {
    callDBus("%(name)s", "/", "%(name)s", "Action", "lyrics");
});
registerShortcut("PochetteAutopilot", "Barre : pilote automatique (anti-veille)", "Meta+Shift+W", function () {
    callDBus("%(name)s", "/", "%(name)s", "Action", "autopilot");
});
workspace.windowRemoved.connect(function (w) {
    if (w === suivie) {
        suivie = null;
        envoyer();
    }
});
suivre(workspace.activeWindow);
""" % {"name": NAME}


class Receiver(dbus.service.Object):
    def __init__(self, bus):
        super().__init__(bus, "/")
        self.last = None

    @dbus.service.method(NAME, in_signature="s")
    def Action(self, name):
        try:
            print(json.dumps({"action": str(name)}), flush=True)
        except BrokenPipeError:
            os._exit(0)

    @dbus.service.method(NAME, in_signature="ss")
    def Active(self, title, app):
        line = json.dumps({"title": str(title), "app": str(app)}, ensure_ascii=False)
        if line == self.last:
            return
        self.last = line
        try:
            print(line, flush=True)
        except BrokenPipeError:
            os._exit(0)  # la barre est partie


def main():
    # Mourir avec la barre : sinon un récepteur orphelin garderait le nom D-Bus.
    try:
        ctypes.CDLL("libc.so.6").prctl(1, signal.SIGTERM)  # PR_SET_PDEATHSIG
    except OSError:
        pass
    if os.getppid() == 1:
        return 0

    DBusGMainLoop(set_as_default=True)
    bus = dbus.SessionBus()
    bus.request_name(NAME, dbus.bus.NAME_FLAG_REPLACE_EXISTING | dbus.bus.NAME_FLAG_DO_NOT_QUEUE)
    Receiver(bus)

    scripting = dbus.Interface(bus.get_object("org.kde.KWin", "/Scripting"), "org.kde.kwin.Scripting")
    fd, path = tempfile.mkstemp(prefix="pochette-fenetre-", suffix=".js")
    with os.fdopen(fd, "w") as f:
        f.write(KWIN_SCRIPT)

    def stop(*_):
        try:
            scripting.unloadScript(SCRIPT)
        except dbus.DBusException:
            pass
        try:
            os.remove(path)
        except OSError:
            pass
        loop.quit()

    try:
        scripting.unloadScript(SCRIPT)
    except dbus.DBusException:
        pass
    try:
        # Méthode surchargée côté KWin : on précise la variante à deux arguments.
        number = int(scripting.loadScript(path, SCRIPT, signature="ss"))
    except dbus.DBusException as e:
        print(f"window_watch: {e}", file=sys.stderr)
        number = -1
    if number < 0:
        print("window_watch: KWin a refusé le script", file=sys.stderr)
        os.remove(path)
        return 1
    # Un script chargé ainsi doit être lancé explicitement.
    try:
        script = bus.get_object("org.kde.KWin", "/Scripting/Script%d" % number)
        dbus.Interface(script, "org.kde.kwin.Script").run()
    except dbus.DBusException:
        scripting.start()

    loop = GLib.MainLoop()
    try:
        from gi.repository import GLibUnix
        add_signal = lambda sig: GLibUnix.signal_add(GLib.PRIORITY_DEFAULT, sig, stop)
    except ImportError:
        add_signal = lambda sig: GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, sig, stop)
    for sig in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        add_signal(sig)
    loop.run()
    return 0


if __name__ == "__main__":
    sys.exit(main())

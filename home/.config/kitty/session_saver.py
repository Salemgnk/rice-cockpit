"""Enregistre en continu l'état de Kitty (onglets, divisions, dossiers) pour le
retrouver à la prochaine ouverture.

Chargé par la ligne « watcher » de kitty.conf. L'enregistrement est toujours différé
de deux secondes : quand Kitty se ferme, ses onglets disparaissent un à un, et sans ce
délai on enregistrerait une session vidée au lieu de la dernière vraie disposition.
Seuls les dossiers et la disposition sont retenus, pas les programmes en cours :
rien n'est relancé tout seul à la restauration.
"""
import os

from kitty.fast_data_types import add_timer

PATH = os.path.expanduser("~/.local/state/kitty/derniere.kitty-session")
DELAY = 2.0      # secondes entre un changement et son enregistrement
PERIOD = 30.0    # enregistrement régulier, pour suivre les changements de dossier

_pending = False
_started = False


def _write(boss):
    global _pending
    _pending = False
    try:
        if any(True for _ in boss.all_tabs):
            boss.save_as_session("--save-only", PATH)
    except Exception:
        pass


def _schedule(boss):
    global _pending, _started
    if not _started:
        _started = True
        add_timer(lambda timer_id: _write(boss), PERIOD, True)
    if _pending:
        return
    _pending = True
    add_timer(lambda timer_id: _write(boss), DELAY, False)


def on_load(boss, data):
    _schedule(boss)


def on_focus_change(boss, window, data):
    if data.get("focused"):
        _schedule(boss)


def on_tab_bar_dirty(boss, window, data):
    _schedule(boss)


def on_title_change(boss, window, data):
    _schedule(boss)

#!/usr/bin/env python3
# island-helpers.py — UN seul processus Python pour les assistants de l'île (24/12/2026 ; avant : un interpréteur par
# assistant, ~24 Mo à eux trois). island-copies.py, island-nethogs.py et, si demandé, island-downloads.py tournent chacun
# dans un fil ; chaque ligne qu'ils écrivent part préfixée de son étiquette (« copies<TAB>{…} »), que
# Singletons/IleHelpers.qml redistribue. Un assistant qui plante est relancé 10 s plus tard ; tout s'arrête avec l'île.
#   island-helpers.py copies nethogs [downloads]
import importlib.util
import os
import sys
import threading
import time

HERE = os.path.dirname(os.path.abspath(__file__))
FILES = {"copies": "island-copies.py", "nethogs": "island-nethogs.py", "downloads": "island-downloads.py"}
PARENT = os.getppid()


class Tagged:
    """Remplace sys.stdout : chaque fil écrit sous l'étiquette de son assistant, ligne par ligne et sans mélange."""

    def __init__(self, real):
        self.real, self.lock, self.local = real, threading.Lock(), threading.local()

    def write(self, s):
        tag = getattr(self.local, "tag", None)
        buf = getattr(self.local, "buf", "") + s
        *lines, self.local.buf = buf.split("\n")
        if tag:
            try:
                with self.lock:
                    for line in lines:
                        self.real.write(tag + "\t" + line + "\n")
                    self.real.flush()
            except (BrokenPipeError, OSError):
                os._exit(0)  # l'île a fermé le tuyau : plus personne pour lire
        return len(s)

    def flush(self):
        pass


def run(tag, out):
    out.local.tag = tag
    path = os.path.join(HERE, FILES[tag])
    while True:
        try:
            spec = importlib.util.spec_from_file_location("ile_" + tag, path)
            mod = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(mod)
            mod.main()
            return  # sortie normale : l'île (parent) a disparu
        except Exception as e:
            print(f"island-helpers: {tag} : {e!r}", file=sys.stderr, flush=True)
            if os.getppid() != PARENT:
                return
            time.sleep(10)


def main():
    tags = [t for t in sys.argv[1:] if t in FILES] or ["copies", "nethogs"]
    out = Tagged(sys.stdout)
    sys.stdout = out
    threads = [threading.Thread(target=run, args=(t, out), name=t, daemon=True) for t in dict.fromkeys(tags)]
    for t in threads:
        t.start()
    while any(t.is_alive() for t in threads) and os.getppid() == PARENT:
        time.sleep(2)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass

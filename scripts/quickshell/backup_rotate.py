"""backup_rotate.py — limite les sauvegardes automatiques de ~/.local/state/backups :
garde les `keep` plus récentes d'un fichier (préfixe « nom. »), supprime le reste."""
import os


def rotate(directory, name, keep=20):
    try:
        files = [f for f in os.listdir(directory) if f.startswith(name + ".")]
        files.sort(key=lambda f: os.path.getmtime(os.path.join(directory, f)), reverse=True)
        for f in files[keep:]:
            os.remove(os.path.join(directory, f))
    except OSError:
        pass

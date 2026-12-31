#!/usr/bin/env python3
"""
My Life OS — Serveur local avec sauvegarde automatique et mise a jour
v3.0.0
"""

import http.server
import json
import os
import sys
import socket
import shutil
import urllib.request
import urllib.error
from pathlib import Path
from datetime import datetime

PORT = 8765
HOST = "0.0.0.0"

# Dossier de sauvegarde configurable (par defaut: ~/ProtonDrive/My Life OS Backups)
# Peut etre change via la variable d'environnement MYLIFEOS_BACKUP_DIR
# ou via le fichier config.json
CONFIG_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "config.json")
DEFAULT_BACKUP_CANDIDATES = [
    os.path.expanduser("~/Proton Drive/My Life OS Backups"),
    os.path.expanduser("~/ProtonDrive/My Life OS Backups"),
    os.path.expanduser("~/proton-drive/My Life OS Backups"),
    # Dossiers de sync courants
    os.path.expanduser("~/Dropbox/My Life OS Backups"),
    os.path.expanduser("~/Google Drive/My Life OS Backups"),
    os.path.expanduser("~/OneDrive/My Life OS Backups"),
]
FALLBACK_BACKUP_DIR = os.path.expanduser("~/.local/share/my-life-os/backups")

# URL du depot GitHub pour les mises a jour
GITHUB_REPO = "anthony-guengard/my-life-os"
GITHUB_VERSION_URL = "https://raw.githubusercontent.com/anthony-guengard/my-life-os/main/version.json"
GITHUB_APP_URL = "https://raw.githubusercontent.com/anthony-guengard/my-life-os/main/index.html"

def load_config():
    """Charge la configuration depuis config.json"""
    config = {"backup_dir": "", "github_repo": ""}
    if os.path.exists(CONFIG_FILE):
        try:
            with open(CONFIG_FILE, "r") as f:
                config.update(json.load(f))
        except Exception:
            pass
    return config

def save_config(config):
    """Sauvegarde la configuration"""
    with open(CONFIG_FILE, "w") as f:
        json.dump(config, f, indent=2)

def get_backup_dir():
    """Determine le dossier de sauvegarde"""
    env_dir = os.environ.get("MYLIFEOS_BACKUP_DIR")
    if env_dir:
        return env_dir

    config = load_config()
    if config.get("backup_dir"):
        return config["backup_dir"]

    # Chercher un dossier Proton Drive existant
    for candidate in DEFAULT_BACKUP_CANDIDATES:
        parent = os.path.dirname(candidate)
        if os.path.isdir(parent):
            return candidate

    return FALLBACK_BACKUP_DIR

class MyLifeOSHandler(http.server.SimpleHTTPRequestHandler):
    def do_POST(self):
        if self.path == "/api/backup":
            self.handle_backup()
        elif self.path == "/api/config":
            self.handle_config_update()
        elif self.path == "/api/check-update":
            self.handle_check_update()
        elif self.path == "/api/apply-update":
            self.handle_apply_update()
        else:
            self.send_error(404)

    def do_GET(self):
        if self.path == "/api/config":
            self.handle_get_config()
        elif self.path == "/api/backups":
            self.handle_list_backups()
        else:
            super().do_GET()

    def handle_backup(self):
        """Sauvegarde les donnees dans un fichier JSON"""
        try:
            length = int(self.headers.get("Content-Length", 0))
            body = self.rfile.read(length)
            data = json.loads(body)

            backup_dir = get_backup_dir()
            os.makedirs(backup_dir, exist_ok=True)

            timestamp = datetime.now().strftime("%Y-%m-%d_%H-%M-%S")
            filename = f"my-life-os-backup-{timestamp}.json"
            filepath = os.path.join(backup_dir, filename)

            export_data = {
                "application": "My Life OS",
                "version": data.get("version", "3.0.0"),
                "exportedAt": datetime.now().isoformat(),
                "items": data.get("items", [])
            }

            with open(filepath, "w", encoding="utf-8") as f:
                json.dump(export_data, f, ensure_ascii=False, indent=2)

            # Garder seulement les 10 dernieres sauvegardes
            backups = sorted(Path(backup_dir).glob("my-life-os-backup-*.json"), reverse=True)
            for old in backups[10:]:
                old.unlink()

            self.send_json(200, {
                "success": True,
                "file": filename,
                "path": backup_dir,
                "count": min(len(backups), 10)
            })
        except Exception as e:
            self.send_json(500, {"success": False, "error": str(e)})

    def handle_list_backups(self):
        """Liste les sauvegardes disponibles"""
        backup_dir = get_backup_dir()
        backups = []
        if os.path.isdir(backup_dir):
            for f in sorted(Path(backup_dir).glob("my-life-os-backup-*.json"), reverse=True):
                try:
                    stat = f.stat()
                    with open(f, "r") as fh:
                        data = json.load(fh)
                    backups.append({
                        "file": f.name,
                        "date": data.get("exportedAt", ""),
                        "count": len(data.get("items", [])),
                        "size": stat.st_size
                    })
                except Exception:
                    pass
        self.send_json(200, {"backups": backups, "dir": backup_dir})

    def handle_get_config(self):
        """Renvoie la configuration actuelle"""
        config = load_config()
        config["backup_dir_resolved"] = get_backup_dir()
        config["backup_dir_exists"] = os.path.isdir(get_backup_dir())
        # Detecter les dossiers cloud disponibles
        cloud_dirs = []
        for c in DEFAULT_BACKUP_CANDIDATES:
            parent = os.path.dirname(c)
            if os.path.isdir(parent):
                cloud_dirs.append({"name": os.path.basename(parent), "path": c})
        config["cloud_dirs"] = cloud_dirs
        self.send_json(200, config)

    def handle_config_update(self):
        """Met a jour la configuration"""
        try:
            length = int(self.headers.get("Content-Length", 0))
            body = self.rfile.read(length)
            new_config = json.loads(body)
            config = load_config()
            config.update(new_config)
            save_config(config)
            self.send_json(200, {"success": True})
        except Exception as e:
            self.send_json(500, {"success": False, "error": str(e)})

    def handle_check_update(self):
        """Verifie si une mise a jour est disponible sur GitHub"""
        config = load_config()
        repo = config.get("github_repo", "")
        if not repo:
            self.send_json(200, {"update_available": False, "reason": "no_repo"})
            return
        try:
            version_url = f"https://raw.githubusercontent.com/{repo}/main/version.json"
            req = urllib.request.Request(version_url, headers={"User-Agent": "MyLifeOS-Updater"})
            with urllib.request.urlopen(req, timeout=5) as resp:
                remote = json.loads(resp.read())
            self.send_json(200, {
                "update_available": remote.get("version", "") != "3.0.0",
                "remote_version": remote.get("version", ""),
                "current_version": "3.0.0",
                "changelog": remote.get("changelog", ""),
                "download_url": remote.get("download_url", "")
            })
        except Exception as e:
            self.send_json(200, {"update_available": False, "reason": "check_failed", "error": str(e)})

    def handle_apply_update(self):
        """Telecharge et applique la mise a jour"""
        config = load_config()
        repo = config.get("github_repo", "")
        if not repo:
            self.send_json(400, {"success": False, "error": "Pas de depot configure"})
            return
        try:
            app_url = f"https://raw.githubusercontent.com/{repo}/main/index.html"
            req = urllib.request.Request(app_url, headers={"User-Agent": "MyLifeOS-Updater"})
            with urllib.request.urlopen(req, timeout=30) as resp:
                new_html = resp.read()

            app_file = os.path.join(os.path.dirname(os.path.abspath(__file__)), "index.html")

            # Backup avant mise a jour
            backup = app_file + ".bak"
            shutil.copy2(app_file, backup)

            with open(app_file, "wb") as f:
                f.write(new_html)

            self.send_json(200, {"success": True, "message": "Mise a jour appliquee. Rechargez la page."})
        except Exception as e:
            self.send_json(500, {"success": False, "error": str(e)})

    def send_json(self, code, data):
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(json.dumps(data).encode())

    def end_headers(self):
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type")
        super().end_headers()

    def do_OPTIONS(self):
        self.send_response(200)
        self.end_headers()

    def log_message(self, format, *args):
        pass  # Silencieux


def get_local_ip():
    """Detecte l'adresse IP locale pour l'acces reseau"""
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("8.8.8.8", 80))
        ip = s.getsockname()[0]
        s.close()
        return ip
    except Exception:
        return "127.0.0.1"


def main():
    app_dir = os.path.dirname(os.path.abspath(__file__))
    os.chdir(app_dir)

    local_ip = get_local_ip()
    url_local = f"http://127.0.0.1:{PORT}/index.html"
    url_network = f"http://{local_ip}:{PORT}/index.html"

    print(f"")
    print(f"  ╔══════════════════════════════════════════════╗")
    print(f"  ║         My Life OS v3.4.0 — Serveur          ║")
    print(f"  ╠══════════════════════════════════════════════╣")
    print(f"  ║  PC      : {url_local}")
    print(f"  ║  Mobile  : {url_network}")
    print(f"  ║  Backups : {get_backup_dir()}")
    print(f"  ╚══════════════════════════════════════════════╝")
    print(f"")
    print(f"  Ouvrez l'adresse Mobile sur votre telephone")
    print(f"  (meme reseau WiFi) puis 'Ajouter a l'ecran d'accueil'")
    print(f"  pour l'installer comme une app.")
    print(f"")
    print(f"  Ctrl+C pour arreter")
    print()

    server = http.server.HTTPServer((HOST, PORT), MyLifeOSHandler)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nServeur arrete.")
        server.server_close()


if __name__ == "__main__":
    main()

#!/bin/bash
# ============================================================
#  My Life OS — Mise a jour VPS depuis GitHub
#  Usage: sudo bash /opt/my-life-os/update-vps.sh
# ============================================================

set -e

APP_DIR="/opt/my-life-os"

echo "Mise a jour de My Life OS..."

cd "$APP_DIR"

# Sauvegarder les donnees locales
if [ -f config.json ]; then
  cp config.json config.json.bak
fi

# Tirer les derniers changements
git fetch origin main
git reset --hard origin/main

# Restaurer config locale
if [ -f config.json.bak ]; then
  mv config.json.bak config.json
fi

# Redemarrer le service
systemctl restart my-life-os

VERSION=$(python3 -c "import json; print(json.load(open('version.json'))['version'])" 2>/dev/null || echo "?")
echo "My Life OS mis a jour en v${VERSION}"
echo "Recharge la page dans ton navigateur."

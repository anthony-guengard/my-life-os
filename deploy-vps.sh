#!/bin/bash
# ============================================================
#  My Life OS — Deploiement VPS + Tailscale
#  Usage: sudo bash deploy-vps.sh
# ============================================================

set -e

APP_NAME="my-life-os"
APP_DIR="/opt/my-life-os"
APP_USER="mylifeos"
APP_PORT=8765
DOMAIN_NAME="my-life-os"

echo ""
echo "  ╔══════════════════════════════════════════════╗"
echo "  ║   My Life OS v3.4.0 — Installation VPS       ║"
echo "  ╠══════════════════════════════════════════════╣"
echo "  ║  1. Installation des dependances              ║"
echo "  ║  2. Configuration du serveur                  ║"
echo "  ║  3. Installation de Tailscale                 ║"
echo "  ║  4. Service systemd                           ║"
echo "  ║  5. Caddy reverse proxy (HTTPS auto)          ║"
echo "  ╚══════════════════════════════════════════════╝"
echo ""

# Verification root
if [ "$EUID" -ne 0 ]; then
  echo "Erreur: lancez avec sudo"
  exit 1
fi

# ---- 1. Dependances ----
echo "[1/5] Installation des paquets..."
apt-get update -qq
apt-get install -y -qq python3 git curl

# ---- 2. Utilisateur et dossier app ----
echo "[2/5] Configuration du serveur..."
if ! id "$APP_USER" &>/dev/null; then
  useradd -r -s /bin/false -m -d "$APP_DIR" "$APP_USER"
fi

mkdir -p "$APP_DIR"
mkdir -p "$APP_DIR/backups"

# Cloner ou mettre a jour depuis GitHub
if [ -d "$APP_DIR/.git" ]; then
  echo "  Mise a jour depuis GitHub..."
  cd "$APP_DIR"
  sudo -u "$APP_USER" git pull origin main 2>/dev/null || git pull origin main
else
  echo "  Clonage depuis GitHub..."
  rm -rf "$APP_DIR"
  git clone https://github.com/anthony-guengard/my-life-os.git "$APP_DIR"
fi

chown -R "$APP_USER:$APP_USER" "$APP_DIR"

# ---- 3. Tailscale ----
echo "[3/5] Installation de Tailscale..."
if ! command -v tailscale &>/dev/null; then
  curl -fsSL https://tailscale.com/install.sh | sh
  echo ""
  echo "  ┌─────────────────────────────────────────────┐"
  echo "  │  Tailscale installe !                        │"
  echo "  │  Lance: sudo tailscale up                    │"
  echo "  │  puis connecte-toi avec ton compte.          │"
  echo "  └─────────────────────────────────────────────┘"
  echo ""
else
  echo "  Tailscale deja installe."
fi

# ---- 4. Service systemd ----
echo "[4/5] Creation du service systemd..."
cat > /etc/systemd/system/${APP_NAME}.service << UNIT
[Unit]
Description=My Life OS Server v3.4.0
After=network.target tailscaled.service
Wants=tailscaled.service

[Service]
Type=simple
User=${APP_USER}
WorkingDirectory=${APP_DIR}
Environment=MYLIFEOS_BACKUP_DIR=${APP_DIR}/backups
ExecStart=/usr/bin/python3 ${APP_DIR}/serveur.py
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
UNIT

systemctl daemon-reload
systemctl enable ${APP_NAME}
systemctl restart ${APP_NAME}
echo "  Service ${APP_NAME} demarre."

# ---- 5. Caddy reverse proxy (HTTPS sur Tailscale) ----
echo "[5/5] Configuration de Caddy (reverse proxy HTTPS)..."
if ! command -v caddy &>/dev/null; then
  apt-get install -y -qq debian-keyring debian-archive-keyring apt-transport-https
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg 2>/dev/null
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' | tee /etc/apt/sources.list.d/caddy-stable.list > /dev/null
  apt-get update -qq
  apt-get install -y -qq caddy
fi

# Caddy config: ecoute sur le nom Tailscale du VPS
# Tailscale genere un certificat HTTPS automatiquement via caddy
mkdir -p /etc/caddy
cat > /etc/caddy/Caddyfile << 'CADDY'
# My Life OS — accessible via Tailscale uniquement
# Remplace "mon-vps" par le nom Tailscale de ta machine
# (visible avec: tailscale status)
#
# Option A: HTTP simple (suffisant avec Tailscale VPN)
:80 {
  root * /opt/my-life-os
  file_server

  # API backend
  handle /api/* {
    reverse_proxy 127.0.0.1:8765
  }
}

# Option B: HTTPS avec certificat Tailscale (decommenter si voulu)
# Necessite: tailscale cert mon-vps.tail12345.ts.net
# mon-vps.tail12345.ts.net {
#   root * /opt/my-life-os
#   file_server
#   handle /api/* {
#     reverse_proxy 127.0.0.1:8765
#   }
#   tls /etc/caddy/certs/mon-vps.crt /etc/caddy/certs/mon-vps.key
# }
CADDY

systemctl enable caddy
systemctl restart caddy
echo "  Caddy configure."

# ---- Resume ----
TS_IP=$(tailscale ip -4 2>/dev/null || echo "non connecte")
TS_NAME=$(tailscale status --self 2>/dev/null | awk '{print $2}' || echo "non connecte")

echo ""
echo "  ╔══════════════════════════════════════════════════════╗"
echo "  ║            Installation terminee !                    ║"
echo "  ╠══════════════════════════════════════════════════════╣"
echo "  ║                                                       ║"
echo "  ║  Adresse Tailscale : http://${TS_IP}                  ║"
echo "  ║  Nom Tailscale     : ${TS_NAME}                       ║"
echo "  ║                                                       ║"
echo "  ║  Sur ton iPhone :                                     ║"
echo "  ║  1. Installe Tailscale depuis l'App Store             ║"
echo "  ║  2. Connecte-toi avec le meme compte                  ║"
echo "  ║  3. Ouvre Safari > http://${TS_IP}                    ║"
echo "  ║  4. Partager > Sur l'ecran d'accueil                  ║"
echo "  ║                                                       ║"
echo "  ║  Commandes utiles :                                   ║"
echo "  ║  sudo systemctl status my-life-os                     ║"
echo "  ║  sudo systemctl restart my-life-os                    ║"
echo "  ║  sudo tailscale status                                ║"
echo "  ║                                                       ║"
echo "  ╚══════════════════════════════════════════════════════╝"
echo ""

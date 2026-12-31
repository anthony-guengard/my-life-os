#!/bin/bash
# My Life OS — Installateur Linux permanent v3.0.0
# Lance une seule fois, ensuite l'app est toujours disponible

set -e

INSTALL_DIR="$HOME/.local/share/my-life-os"
BIN_DIR="$HOME/.local/bin"
DESKTOP_DIR="$HOME/.local/share/applications"
APP_FILE="My_Life_OS_version_finale.html"

echo "============================================"
echo "  My Life OS v3.0.0 — Installation Linux"
echo "============================================"
echo ""

# Trouver le dossier source (la ou se trouve ce script)
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

if [ ! -f "$SCRIPT_DIR/$APP_FILE" ]; then
  echo "ERREUR: $APP_FILE introuvable dans $SCRIPT_DIR"
  exit 1
fi

# Installer python3 si absent
if ! command -v python3 &>/dev/null; then
  echo "Installation de python3..."
  sudo apt-get update && sudo apt-get install -y python3
fi

# Creer les dossiers
mkdir -p "$INSTALL_DIR"
mkdir -p "$BIN_DIR"
mkdir -p "$DESKTOP_DIR"

# Copier les fichiers de l'app
echo "Copie des fichiers dans $INSTALL_DIR ..."
cp "$SCRIPT_DIR/$APP_FILE" "$INSTALL_DIR/"
[ -f "$SCRIPT_DIR/serveur.py" ] && cp "$SCRIPT_DIR/serveur.py" "$INSTALL_DIR/"
[ -f "$SCRIPT_DIR/manifest.json" ] && cp "$SCRIPT_DIR/manifest.json" "$INSTALL_DIR/"
[ -f "$SCRIPT_DIR/icone.png" ] && cp "$SCRIPT_DIR/icone.png" "$INSTALL_DIR/"

# Creer le lanceur dans ~/.local/bin
cat > "$BIN_DIR/my-life-os" << 'LAUNCHER'
#!/bin/bash
PORT=8765
APP_DIR="$HOME/.local/share/my-life-os"
APP_FILE="My_Life_OS_version_finale.html"
URL="http://127.0.0.1:$PORT/$APP_FILE"

# Verifier si deja lance
if curl -s -o /dev/null "http://127.0.0.1:$PORT/" 2>/dev/null; then
  echo "My Life OS est deja en cours. Ouverture du navigateur..."
  xdg-open "$URL" 2>/dev/null || sensible-browser "$URL" 2>/dev/null &
  exit 0
fi

echo "Demarrage de My Life OS v3.0.0..."
cd "$APP_DIR"

# Utiliser serveur.py (avance) si disponible
if [ -f "$APP_DIR/serveur.py" ]; then
  python3 "$APP_DIR/serveur.py" &
else
  python3 -m http.server $PORT --bind 127.0.0.1 &
fi
SERVER_PID=$!

sleep 1

if kill -0 $SERVER_PID 2>/dev/null; then
  echo "Serveur demarre sur le port $PORT (PID $SERVER_PID)"
  xdg-open "$URL" 2>/dev/null || sensible-browser "$URL" 2>/dev/null &
  echo ""
  echo "My Life OS est pret !"
  echo "Sauvegardes fichier activees."
  echo "Ctrl+C pour arreter."
  echo ""
  wait $SERVER_PID
else
  echo "Erreur au demarrage du serveur."
  exit 1
fi
LAUNCHER
chmod +x "$BIN_DIR/my-life-os"

# Creer le fichier .desktop
ICON_PATH="$INSTALL_DIR/icone.png"
[ ! -f "$ICON_PATH" ] && ICON_PATH="utilities-terminal"

cat > "$DESKTOP_DIR/my-life-os.desktop" << DESKTOP
[Desktop Entry]
Name=My Life OS
Comment=Tableau de bord personnel v3.0.0
Exec=$BIN_DIR/my-life-os
Icon=$ICON_PATH
Terminal=false
Type=Application
Categories=Utility;Office;
StartupNotify=true
DESKTOP
chmod +x "$DESKTOP_DIR/my-life-os.desktop"

# Copier aussi sur le Bureau si il existe
for BUREAU in "$HOME/Bureau" "$HOME/Desktop"; do
  if [ -d "$BUREAU" ]; then
    cp "$DESKTOP_DIR/my-life-os.desktop" "$BUREAU/"
    chmod +x "$BUREAU/my-life-os.desktop"
    echo "Raccourci cree sur le Bureau."
  fi
done

# Ajouter ~/.local/bin au PATH si pas deja fait
if ! echo "$PATH" | grep -q "$BIN_DIR"; then
  SHELL_RC="$HOME/.bashrc"
  [ -f "$HOME/.zshrc" ] && SHELL_RC="$HOME/.zshrc"
  if ! grep -q 'local/bin' "$SHELL_RC" 2>/dev/null; then
    echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$SHELL_RC"
    echo "PATH mis a jour dans $SHELL_RC"
  fi
  export PATH="$BIN_DIR:$PATH"
fi

echo ""
echo "============================================"
echo "  Installation terminee !"
echo "============================================"
echo ""
echo "Pour lancer My Life OS, au choix :"
echo ""
echo "  1. Taper dans un terminal :"
echo "     my-life-os"
echo ""
echo "  2. Chercher 'My Life OS' dans le menu des applications"
echo ""
echo "  3. Double-cliquer sur l'icone du Bureau"
echo ""
echo "Les donnees sont dans le navigateur (localStorage)."
echo "L'app est installee dans : $INSTALL_DIR"
echo ""

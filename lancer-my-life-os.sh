#!/bin/bash
# =============================================================
#  My Life OS v3.0.0 - lanceur Linux avec serveur avance
#  Utilise serveur.py (sauvegardes + mises a jour) si disponible,
#  sinon python3 -m http.server comme avant.
# =============================================================

PORT=8765
FICHIER="My_Life_OS_version_finale.html"
URL="http://127.0.0.1:${PORT}/${FICHIER}"

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR" || exit 1

echo "=== My Life OS v3.0.0 ==="
echo "Dossier : $DIR"

if [ ! -f "$FICHIER" ]; then
    echo "Erreur : $FICHIER introuvable."
    read -r -p "Appuyez sur Entree pour fermer..."
    exit 1
fi

# Deja lance ?
if curl -s --max-time 1 "http://127.0.0.1:${PORT}/" 2>/dev/null | grep -q "My Life"; then
    echo "My Life OS tourne deja, ouverture du navigateur."
    xdg-open "$URL" 2>/dev/null &
    exit 0
fi

# Port occupe ?
if ss -tlnp 2>/dev/null | grep -q ":${PORT} " || \
   lsof -nP -iTCP:${PORT} -sTCP:LISTEN >/dev/null 2>&1; then
    echo "Erreur : le port ${PORT} est deja utilise."
    read -r -p "Appuyez sur Entree pour fermer..."
    exit 1
fi

# Trouver Python 3
PY=""
for c in python3 python; do
    if command -v "$c" >/dev/null 2>&1; then
        if "$c" -c "import sys; sys.exit(0 if sys.version_info[0]>=3 else 1)" 2>/dev/null; then
            PY="$c"; break
        fi
    fi
done

if [ -z "$PY" ]; then
    echo "Python 3 non installe. Installez-le avec : sudo apt install python3"
    echo "Ouverture en mode fichier..."
    xdg-open "$DIR/$FICHIER" 2>/dev/null &
    sleep 2; exit 0
fi

# Choisir le serveur : serveur.py (avance) ou http.server (simple)
if [ -f "$DIR/serveur.py" ]; then
    echo "Demarrage du serveur avance (sauvegardes + mises a jour)..."
    "$PY" "$DIR/serveur.py" &
else
    echo "Demarrage du serveur simple sur le port ${PORT}..."
    "$PY" -m http.server "$PORT" --bind 127.0.0.1 --directory "$DIR" >/dev/null 2>&1 &
fi
SERVER_PID=$!

arreter() {
    trap - EXIT INT TERM HUP
    kill "$SERVER_PID" 2>/dev/null
    echo "Serveur arrete."
    exit 0
}
trap arreter EXIT INT TERM HUP

# Attendre que le serveur reponde (5 s max)
for _ in $(seq 1 50); do
    curl -s --max-time 1 -o /dev/null "http://127.0.0.1:${PORT}/" && break
    if ! kill -0 "$SERVER_PID" 2>/dev/null; then
        echo "Erreur : le serveur n'a pas pu demarrer."
        read -r -p "Appuyez sur Entree pour fermer..."
        exit 1
    fi
    sleep 0.1
done

xdg-open "$URL" 2>/dev/null &
echo ""
echo "My Life OS est ouvert : $URL"
echo "Sauvegardes automatiques activees."
echo "Ctrl+C pour arreter."
wait "$SERVER_PID"

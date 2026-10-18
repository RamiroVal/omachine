#!/bin/bash

# Instala (o actualiza) el plugin rami.game-mode desde este proyecto en la
# configuracion de Omarchy y lo habilita en la barra.
#
# Uso:
#   ./install.sh            instala + habilita
#   ./install.sh --copy     copia en vez de enlazar (desarrollo con symlink es
#                           lo comodo, pero si prefieres una copia real usa esto)
#   ./install.sh --remove   desinstala (quita el enlace/copia y deshabilita)

set -euo pipefail

PLUGIN_ID="rami.game-mode"
PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_SRC="$PROJECT_DIR/plugin"
PLUGIN_DEST="$HOME/.config/omarchy/plugins/$PLUGIN_ID"
MODE="link"

for arg in "$@"; do
  case "$arg" in
  --copy) MODE="copy" ;;
  --remove) MODE="remove" ;;
  -h | --help)
    echo "Usage: $0 [--copy | --remove]"
    exit 0
    ;;
  esac
done

command -v omarchy >/dev/null 2>&1 || { echo "omarchy CLI no encontrado" >&2; exit 1; }

echo "> Validando manifest..."
omarchy plugin validate "$PLUGIN_SRC"

if [[ $MODE == "remove" ]]; then
  echo "> Deshabilitando $PLUGIN_ID..."
  omarchy plugin disable "$PLUGIN_ID" 2>/dev/null || true
  echo "> Quitando $PLUGIN_DEST..."
  rm -rf "$PLUGIN_DEST"
  echo "Listo."
  exit 0
fi

mkdir -p "$HOME/.config/omarchy/plugins"

if [[ $MODE == "link" ]]; then
  if [[ -L $PLUGIN_DEST ]]; then
    ln -sfn "$PLUGIN_SRC" "$PLUGIN_DEST"
  else
    rm -rf "$PLUGIN_DEST"
    ln -s "$PLUGIN_SRC" "$PLUGIN_DEST"
  fi
  echo "> Enlazado: $PLUGIN_DEST -> $PLUGIN_SRC"
else
  mkdir -p "$PLUGIN_DEST"
  cp -r "$PLUGIN_SRC"/. "$PLUGIN_DEST/"
  echo "> Copiado a $PLUGIN_DEST"
fi

# El wrapper de gamescope a PATH del usuario para que las entradas puedan
# usarlo ("action": "omarchy-gamescope ..."). No sobreescribe.
if [[ ! -e "$HOME/.local/bin/omarchy-gamescope" ]]; then
  mkdir -p "$HOME/.local/bin"
  cp "$PROJECT_DIR/gamescope/omarchy-gamescope" "$HOME/.local/bin/omarchy-gamescope"
  chmod +x "$HOME/.local/bin/omarchy-gamescope"
  echo "> Instalado ~/.local/bin/omarchy-gamescope"
fi

# El demonio y helpers deben ser ejecutables (pierden el bit al copiarse).
chmod +x "$PLUGIN_DEST"/bin/* 2>/dev/null || true

if command -v omarchy-shell >/dev/null 2>&1 && omarchy-shell shell ping >/dev/null 2>&1; then
  echo "> Rescaneando plugins..."
  omarchy-shell shell rescanPlugins
  sleep 1
  echo "> Habilitando $PLUGIN_ID en la barra..."
  omarchy plugin enable "$PLUGIN_ID" --section right || {
    echo "El plugin quedo instalado pero no habilitado. La shell podria no estar activa;" >&2
    echo "cuando vuelvas a entrar, corre: omarchy plugin enable $PLUGIN_ID --section right" >&2
  }
  echo "> Reiniciando shell para cargar entry points..."
  omarchy restart shell 2>/dev/null || true
else
  echo "La shell no responde; dejala en ejecucion y corre luego:"
  echo "  omarchy plugin enable $PLUGIN_ID --section right"
  echo "  omarchy restart shell"
fi

echo "Listo. Entra al modo consola desde el icono de mando de la barra,"
echo "o con: omarchy-shell shell toggle rami.game-mode"

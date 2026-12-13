#!/usr/bin/env bash
set -euo pipefail

if [[ "$(uname -s)" != "Linux" ]]; then
  echo "Este instalador es solo para Linux."
  exit 1
fi

source_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
install_dir="$HOME/.local/share/appventas-print-bridge"
config_dir="${XDG_CONFIG_HOME:-$HOME/.config}/appventas-print-bridge"
unit_dir="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
autostart_dir="${XDG_CONFIG_HOME:-$HOME/.config}/autostart"

if ! command -v python3 >/dev/null 2>&1; then
  echo "Falta Python 3. Instálalo desde el gestor de programas de Linux y vuelve a ejecutar este archivo."
  exit 1
fi
if ! command -v lp >/dev/null 2>&1; then
  echo "Falta el cliente de impresión CUPS (comando lp)."
  echo "En Ubuntu/Debian puedes instalarlo con: sudo apt install cups-client"
  echo "Después vuelve a ejecutar Instalar.sh."
  exit 1
fi

mkdir -p "$install_dir" "$config_dir"
install -m 755 "$source_dir/connector.py" "$install_dir/connector.py"
install -m 755 "$source_dir/Desinstalar.sh" "$install_dir/Desinstalar.sh"

# Prefer a user systemd service; fall back to the desktop autostart standard.
if command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1; then
  mkdir -p "$unit_dir"
  python_path="$(command -v python3)"
  systemd_quote() {
    local value="${1//\\/\\\\}"
    value="${value//\"/\\\"}"
    printf '"%s"' "$value"
  }
  cat > "$unit_dir/appventas-print-bridge.service" <<EOF
[Unit]
Description=APPVentas Print Bridge Linux
After=default.target

[Service]
Type=simple
ExecStart=$(systemd_quote "$python_path") $(systemd_quote "$install_dir/connector.py")
Restart=on-failure
RestartSec=3

[Install]
WantedBy=default.target
EOF
  systemctl --user daemon-reload
  systemctl --user enable --now appventas-print-bridge.service
  rm -f "$autostart_dir/appventas-print-bridge.desktop"
  echo "Conector instalado e iniciado como servicio de usuario."
else
  mkdir -p "$autostart_dir"
  python3 - "$autostart_dir/appventas-print-bridge.desktop" "$install_dir/connector.py" <<'PY'
import sys
from pathlib import Path

def desktop_arg(value):
    return value.replace("\\", "\\\\").replace(" ", "\\s").replace('"', '\\"')

target = Path(sys.argv[1])
script = desktop_arg(sys.argv[2])
target.write_text(
    "[Desktop Entry]\nType=Application\nName=APPVentas Print Bridge\n"
    f"Exec=/usr/bin/python3 {script}\nX-GNOME-Autostart-enabled=true\n",
    encoding="utf-8",
)
target.chmod(0o644)
PY
  mkdir -p "$HOME/.cache/appventas-print-bridge"
  nohup python3 "$install_dir/connector.py" \
    >"$HOME/.cache/appventas-print-bridge/connector.log" 2>&1 &
  echo "$!" > "$HOME/.cache/appventas-print-bridge/connector.pid"
  echo "Conector instalado. Se iniciará automáticamente al entrar a tu sesión de Linux."
fi

applications_dir="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
mkdir -p "$applications_dir"
python3 - "$applications_dir/appventas-print-bridge-uninstall.desktop" "$install_dir/Desinstalar.sh" <<'PY'
import sys
from pathlib import Path

def desktop_arg(value):
    return value.replace("\\", "\\\\").replace(" ", "\\s").replace('"', '\\"')

target = Path(sys.argv[1])
script = desktop_arg(sys.argv[2])
target.write_text(
    "[Desktop Entry]\nType=Application\nName=Desinstalar APPVentas Print Bridge\n"
    f"Exec=/usr/bin/bash {script}\nIcon=printer\nCategories=Utility;\n",
    encoding="utf-8",
)
target.chmod(0o644)
PY

echo
echo "Listo. Abre App de Ventas > Ajustes de impresión y activa este equipo como receptor."
echo "Para quitarlo, busca ‘Desinstalar APPVentas Print Bridge’ en las aplicaciones."


#!/usr/bin/env bash
set -euo pipefail

install_dir="$HOME/.local/share/appventas-print-bridge"
expected_dir="$(cd -- "$HOME/.local/share" 2>/dev/null && pwd)/appventas-print-bridge"
if [[ "$install_dir" != "$expected_dir" ]]; then
  echo "No se pudo validar la carpeta del conector."
  exit 1
fi

unit_name="appventas-print-bridge.service"
unit_file="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/$unit_name"
autostart_file="${XDG_CONFIG_HOME:-$HOME/.config}/autostart/appventas-print-bridge.desktop"
launcher_file="${XDG_DATA_HOME:-$HOME/.local/share}/applications/appventas-print-bridge-uninstall.desktop"
pid_file="$HOME/.cache/appventas-print-bridge/connector.pid"

if command -v systemctl >/dev/null 2>&1; then
  systemctl --user disable --now "$unit_name" >/dev/null 2>&1 || true
fi
rm -f "$unit_file" "$autostart_file" "$launcher_file"
if [[ -f "$pid_file" ]]; then
  pid="$(cat "$pid_file" 2>/dev/null || true)"
  if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
    args="$(ps -p "$pid" -o args= 2>/dev/null || true)"
    if [[ "$args" == *"$install_dir/connector.py"* ]]; then
      kill "$pid" 2>/dev/null || true
    fi
  fi
fi
rm -rf -- "$install_dir"
rm -rf -- "$HOME/.cache/appventas-print-bridge"
rm -rf -- "${XDG_CONFIG_HOME:-$HOME/.config}/appventas-print-bridge"
if command -v systemctl >/dev/null 2>&1; then
  systemctl --user daemon-reload >/dev/null 2>&1 || true
fi
echo "APPVentas Print Bridge se desinstaló de este usuario."


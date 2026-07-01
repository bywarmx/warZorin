#!/bin/bash

# Asegurar privilegios de root
if [ "$EUID" -ne 0 ]; then
  echo "Por favor, ejecuta este script como root o usando sudo."
  exit 1
fi

echo "=== Iniciando Desinstalación de Cloudflare WARP y Enrutamiento Personalizado ==="

# 1. Desconectar WARP
if command -v warp-cli &> /dev/null; then
  echo "Desconectando y eliminando registro de Cloudflare WARP..."
  warp-cli --accept-tos disconnect 2>/dev/null
  warp-cli --accept-tos registration delete 2>/dev/null
fi

# 2. Detener y deshabilitar el servicio Systemd
if systemctl is-active --quiet warp-routing.service || systemctl is-enabled --quiet warp-routing.service 2>/dev/null; then
  echo "Deteniendo y deshabilitando warp-routing.service..."
  systemctl stop warp-routing.service 2>/dev/null
  systemctl disable warp-routing.service 2>/dev/null
fi

# 3. Eliminar archivos de configuración del servicio y enrutamiento
echo "Limpiando archivos de configuración del sistema..."
rm -f /etc/systemd/system/warp-routing.service
rm -f /usr/local/bin/apply-warp-routing.sh
systemctl daemon-reload

# 4. Limpiar reglas y rutas aplicadas en caliente (Tabla 200)
echo "Restaurando configuración de enrutamiento IP..."
ip rule del table 200 2>/dev/null
# Hacerlo dos veces si hay múltiples IPs en la tabla 200
while ip rule show | grep -q "lookup 200"; do
  ip rule del table 200 2>/dev/null
done
ip route flush table 200 2>/dev/null

# 5. Detener y deshabilitar el daemon de WARP
if systemctl is-active --quiet warp-svc; then
  echo "Deteniendo warp-svc..."
  systemctl stop warp-svc
  systemctl disable warp-svc
fi

# 6. Desinstalar paquete Cloudflare WARP y repositorio
echo "Desinstalando paquete cloudflare-warp..."
apt-get remove --purge -y cloudflare-warp
apt-get autoremove -y

# Eliminar repositorio oficial
rm -f /etc/apt/sources.list.d/cloudflare-client.list
rm -f /usr/share/keyrings/cloudflare-warp-archive-keyring.gpg
apt-get update -y

echo "=== Desinstalación Completada Exitosamente ==="
echo "El sistema ha vuelto a su estado de red original."

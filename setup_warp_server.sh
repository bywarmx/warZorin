#!/bin/bash

# Evitar ejecución interactiva, asegurar privilegios de root
if [ "$EUID" -ne 0 ]; then
  echo "Por favor, ejecuta este script como root o usando sudo."
  exit 1
fi

echo "=== Iniciando configuración de Cloudflare WARP en Servidor con IP Pública ==="

# 1. Detectar Interfaz, Gateway e IPs locales actuales (antes de conectar WARP)
DEFAULT_IFACE=$(ip route show | grep default | awk '{print $5}' | head -n1)
DEFAULT_GW=$(ip route show | grep default | awk '{print $3}' | head -n1)

if [ -z "$DEFAULT_IFACE" ] || [ -z "$DEFAULT_GW" ]; then
  echo "Error: No se pudo detectar la interfaz o el gateway predeterminado."
  exit 1
fi

echo "Interfaz física detectada: $DEFAULT_IFACE"
echo "Gateway físico detectado: $DEFAULT_GW"

# Obtener IPs asociadas a la interfaz física
IPS=$(ip -4 addr show dev "$DEFAULT_IFACE" | grep inet | awk '{print $2}' | cut -d/ -f1)

echo "IPs detectadas en la interfaz física:"
echo "$IPS"

# 2. Instalar Cloudflare WARP si no está instalado
if ! command -v warp-cli &> /dev/null; then
  echo "Instalando Cloudflare WARP..."
  
  # Instalar dependencias necesarias
  apt-get update -y && apt-get install -y curl gnupg lsb-release
  
  # Añadir repositorio oficial de Cloudflare
  curl -fsSL https://pkg.cloudflareclient.com/pubkey.gpg | gpg --yes --dearmor --output /usr/share/keyrings/cloudflare-warp-archive-keyring.gpg
  echo "deb [signed-by=/usr/share/keyrings/cloudflare-warp-archive-keyring.gpg] https://pkg.cloudflareclient.com/ $(lsb_release -cs) main" | tee /etc/apt/sources.list.d/cloudflare-client.list
  
  # Actualizar e instalar
  apt-get update -y
  apt-get install -y cloudflare-warp
else
  echo "Cloudflare WARP ya está instalado."
fi

# Asegurar que el servicio warp-svc esté activo
systemctl enable --now warp-svc

# Esperar unos segundos a que warp-svc esté completamente listo
sleep 3

# 3. Registrar WARP si no está registrado
if ! warp-cli registration show &>/dev/null; then
  echo "Registrando Cloudflare WARP..."
  warp-cli --accept-tos registration new
fi

# Configurar el modo a túnel global (VPN)
warp-cli --accept-tos mode warp

# Asegurar exclusión de redes locales y el rango de Tailscale (100.64.0.0/10) en el Split Tunnel de WARP
echo "Configurando exclusiones de red local y Tailscale en WARP..."
warp-cli --accept-tos tunnel ip add-range 100.64.0.0/10 2>/dev/null
warp-cli --accept-tos tunnel ip add-range 192.168.0.0/16 2>/dev/null
warp-cli --accept-tos tunnel ip add-range 10.0.0.0/8 2>/dev/null
warp-cli --accept-tos tunnel ip add-range 172.16.0.0/12 2>/dev/null

# 4. Crear las reglas de Policy-Based Routing
# Creamos un script auxiliar para aplicar las reglas de enrutamiento
ROUTING_SCRIPT="/usr/local/bin/apply-warp-routing.sh"

cat <<EOF > "$ROUTING_SCRIPT"
#!/bin/bash
# Script de enrutamiento para mantener acceso a la IP pública con WARP activo
# Generado automáticamente por setup_warp_server.sh

DEFAULT_IFACE="$DEFAULT_IFACE"
DEFAULT_GW="$DEFAULT_GW"

# Limpiar reglas y rutas previas de la tabla 200 para evitar duplicados
ip rule del table 200 2>/dev/null
ip route flush table 200 2>/dev/null

# Añadir ruta por defecto a la tabla 200 a través del gateway original
ip route add default via "\$DEFAULT_GW" dev "\$DEFAULT_IFACE" table 200

# Añadir reglas de enrutamiento por políticas de origen para cada IP física detectada
EOF

# Añadir cada IP al script generado
for IP in $IPS; do
  echo "ip rule add from $IP table 200" >> "$ROUTING_SCRIPT"
done

chmod +x "$ROUTING_SCRIPT"

# Ejecutar las reglas inmediatamente
echo "Aplicando reglas de enrutamiento..."
"$ROUTING_SCRIPT"

# 5. Configurar persistencia al reiniciar el servidor
# Creamos un servicio systemd que se ejecute después de que la red y warp estén listos
SERVICE_PATH="/etc/systemd/system/warp-routing.service"

cat <<EOF > "$SERVICE_PATH"
[Unit]
Description=Configurar enrutamiento para IP pública con Cloudflare WARP
After=network.target network-online.target warp-svc.service
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=$ROUTING_SCRIPT
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

# Habilitar el servicio persistente
systemctl daemon-reload
systemctl enable warp-routing.service

# 6. Conectar WARP
echo "Conectando a Cloudflare WARP..."
warp-cli --accept-tos connect

echo "=== Configuración Completada Exitosamente ==="
echo "El servidor utilizará WARP para peticiones salientes."
echo "La IP pública original seguirá respondiendo a conexiones entrantes (como ttyd)."
echo "Puedes verificar la IP saliente ejecutando: curl https://ifconfig.me"

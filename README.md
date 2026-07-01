# ⚡ Cloudflare WARP con Policy-Based Routing (PBR)

Este repositorio contiene un conjunto de scripts diseñados para instalar y configurar **Cloudflare WARP** en servidores Linux (Debian, Ubuntu, Zorin OS) que cuentan con una IP pública o local dedicada. 

El propósito principal es **enrutar todo el tráfico saliente a través de la VPN de WARP**, mientras se **mantiene intacto y accesible el tráfico entrante** hacia la IP del servidor (como servicios HTTP, SSH, `ttyd`, etc.), solucionando el problema clásico de *enrutamiento asimétrico* que rompe las conexiones entrantes al activar una VPN.

---

## 🛠️ Cómo Funciona (Arquitectura de Red)

Por defecto, al activar una VPN, el sistema operativo cambia su ruta por defecto para mandar todo el tráfico saliente por el túnel. Si un cliente externo intenta conectarse a la IP pública del servidor, el paquete entra por la tarjeta física, pero el servidor intenta responder a través del túnel de la VPN. El cliente descarta esta respuesta porque proviene de una IP inesperada, rompiendo la conectividad.

Este script implementa **Policy-Based Routing (Enrutamiento Basado en Políticas)**:

1. **Tabla de Rutas Secundaria (Tabla 200):** Se crea una tabla que apunta directamente al Gateway físico original del servidor.
2. **Reglas de Origen (IP Rule):** Se añade una regla al Kernel para que cualquier paquete cuyo origen sea una IP física del propio servidor use la *Tabla 200* en lugar de la tabla principal de WARP.
3. **Flujo de Respuesta Directo:** Las peticiones iniciadas por tu servidor salen enmascaradas por WARP. Las respuestas a peticiones externas entrantes salen de vuelta por tu interfaz física original de manera transparente.

---

## 📦 Archivos del Proyecto

* [setup_warp_server.sh](file:///home/bywarrior/Descargas/vps/setup_warp_server.sh) ➔ Script automatizado de instalación y enrutamiento.
* [uninstall_warp_server.sh](file:///home/bywarrior/Descargas/vps/uninstall_warp_server.sh) ➔ Script de desinstalación y limpieza total.
* [README.md](file:///home/bywarrior/Descargas/vps/README.md) ➔ Documentación y manual de uso.

---

## 🚀 Instalación y Configuración

Puedes descargar e instalar los scripts utilizando cualquiera de los siguientes métodos:

### Opción 1: Usando Git (Clonar repositorio completo)
```bash
# 1. Clonar el repositorio y acceder a la carpeta
git clone https://github.com/bywarmx/warZorin.git
cd warZorin

# 2. Asignar permisos de ejecución al script
chmod +x setup_warp_server.sh

# 3. Ejecutar la instalación en segundo plano como root/sudo
sudo nohup ./setup_warp_server.sh > warp_setup.log 2>&1 &

# 4. Monitorear el progreso en tiempo real
tail -f warp_setup.log
```

### Opción 2: Usando curl (Descarga directa de scripts)
```bash
# 1. Descargar los scripts
curl -O https://raw.githubusercontent.com/bywarmx/warZorin/main/setup_warp_server.sh
curl -O https://raw.githubusercontent.com/bywarmx/warZorin/main/uninstall_warp_server.sh

# 2. Asignar permisos de ejecución
chmod +x setup_warp_server.sh

# 3. Ejecutar la instalación en segundo plano como root/sudo
sudo nohup ./setup_warp_server.sh > warp_setup.log 2>&1 &

# 4. Monitorear el progreso en tiempo real
tail -f warp_setup.log
```

### Opción 3: Usando wget (Descarga directa de scripts)
```bash
# 1. Descargar los scripts
wget https://raw.githubusercontent.com/bywarmx/warZorin/main/setup_warp_server.sh
wget https://raw.githubusercontent.com/bywarmx/warZorin/main/uninstall_warp_server.sh

# 2. Asignar permisos de ejecución
chmod +x setup_warp_server.sh

# 3. Ejecutar la instalación en segundo plano como root/sudo
sudo nohup ./setup_warp_server.sh > warp_setup.log 2>&1 &

# 4. Monitorear el progreso en tiempo real
tail -f warp_setup.log
```

> [!NOTE]
> Una vez que el archivo de log muestre `=== Configuración Completada Exitosamente ===`, puedes presionar `Ctrl + C` para salir del monitoreo.

---

## 🔍 Verificación del Sistema

Una vez finalizada la instalación, ejecuta estas pruebas para confirmar el correcto funcionamiento:

### 1. Verificar tráfico saliente (Debe pasar por WARP)
```bash
curl https://ipinfo.io/json
```
* **Resultado esperado:** Debería devolver información geográfica de Cloudflare y una IP distinta a tu IP real de conexión.

### 2. Verificar tráfico entrante (Debe seguir activo)
Accede desde un navegador externo o máquina remota a tus servicios expuestos en la IP pública original:
```bash
http://<TU_IP_PUBLICA>/ttyd/
```
* **Resultado esperado:** Los servicios deben cargar de forma rápida e ininterrumpida.

### 3. Inspeccionar Reglas del Kernel
Puedes comprobar qué IPs se están desviando del túnel WARP hacia la ruta original:
```bash
ip rule show
```
* Deberías observar líneas que redirigen tu IP local y pública a la tabla 200:
  `from <TU_IP_FISICA> lookup 200`

Para ver el gateway que está usando la tabla 200:
```bash
ip route show table 200
```

---

## 🛡️ Compatibilidad con Tailscale y Redes Locales (Split Tunneling)

El script está configurado para garantizar que **las conexiones remotas a través de redes locales y VPNs como Tailscale funcionen sin interrupciones**. 

Por defecto, el script de instalación configura explícitamente los rangos de exclusión en el Split Tunneling de WARP:
- `100.64.0.0/10` ➔ Rango completo de IPs de Tailscale.
- `192.168.0.0/16`, `10.0.0.0/8`, `172.16.0.0/12` ➔ Rangos de red privada local (RFC1918).

### ¿Por qué funciona?
1. **Tráfico Entrante de Tailscale:** Cuando te conectas remotamente a tu servidor a través de su IP de Tailscale (ej. `100.x.x.x`), la respuesta es procesada directamente por el servicio `tailscaled` sin ser interceptada por WARP gracias a la exclusión del rango `100.64.0.0/10`.
2. **Tráfico Saliente hacia Tailscale:** Si tu servidor necesita enviar datos a otro nodo de Tailscale, el Kernel enruta el tráfico directamente por la interfaz `tailscale0`, ignorando el túnel de WARP.

---

## ☁️ Coexistencia con Cloudflare Tunnel (cloudflared)

Este esquema de red es totalmente compatible con la ejecución de **Cloudflare Tunnel (`cloudflared`)** simultáneamente en el mismo servidor:

1. **Tráfico Saliente (WARP):** WARP intercepta y protege todas las conexiones iniciadas por el servidor hacia internet de forma habitual.
2. **Túnel de Cloudflared (Conexión Establecida):** El daemon `cloudflared` funciona estableciendo conexiones salientes persistentes hacia los servidores de Cloudflare. Estas conexiones se establecen exitosamente sobre la interfaz de WARP (`warp0`) o se omiten internamente por su compatibilidad nativa. Al ser de origen saliente, las respuestas de tráfico del túnel no sufren problemas de enrutamiento asimétrico y viajan con normalidad.
3. **Tráfico de Clientes a Servicios Locales:** Cuando un cliente externo accede a través del túnel (p. ej., apuntando a un subdominio gestionado por Cloudflare), `cloudflared` recibe las peticiones y las entrega localmente a los servicios del servidor (p. ej., a `localhost` o `127.0.0.1`). Al ser tráfico de loopback, WARP no interviene.
4. **Acceso Opcional por IP Directa (PBR):** Si el cliente opta por conectarse directamente a la IP pública física del servidor (p. ej., para SSH o servicios no enrutados por el túnel), las reglas de Policy-Based Routing (Tabla 200) garantizan que el servidor responda utilizando la interfaz física de origen, permitiendo la coexistencia limpia de los tres métodos de acceso.

---

## 🗑️ Desinstalación y Limpieza Completa

Si deseas retirar WARP y revertir todas las modificaciones de red aplicadas, ejecuta el desinstalador:

```bash
# 1. Asignar permisos de ejecución al desinstalador
chmod +x uninstall_warp_server.sh

# 2. Ejecutar la desinstalación completa
sudo ./uninstall_warp_server.sh
```

### ¿Qué hace el desinstalador?
* Desconecta y elimina el registro de `cloudflare-warp`.
* Detiene y deshabilita permanentemente el servicio de enrutamiento Systemd (`warp-routing.service`).
* Elimina los scripts auxiliares en `/usr/local/bin/` y `/etc/systemd/system/`.
* Limpia del kernel las reglas y la tabla de enrutamiento auxiliar (`200`).
* Desinstala el paquete `cloudflare-warp` mediante `apt-get --purge`.
* Elimina los repositorios de paquetes de Cloudflare y sus firmas GPG del sistema para no dejar residuos.

---

> [!IMPORTANT]
> El servicio persistente de Systemd garantiza que si tu servidor o PC se reinicia, las reglas de enrutamiento PBR vuelvan a cargarse antes de que se inicien tus aplicaciones web, previniendo cualquier caída del servicio.

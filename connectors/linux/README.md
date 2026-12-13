# APPVentas Print Bridge for Linux

Conector local para recibir un recibo desde la app web APPVentas y ponerlo en
la cola de impresión predeterminada de CUPS. Usa solo Python 3 y el comando
`lp`; no contiene dependencias de Python ni se conecta a Firebase directamente.

## Instalación

1. Descarga y extrae `APPVentasPrintBridge-Linux-Setup.tar.gz`.
2. Abre la carpeta extraída y ejecuta `Instalar.sh`.
3. En APPVentas, abre **Ajustes de impresión** y activa este equipo como
   receptor.

El instalador no requiere permisos de administrador. Añade un servicio de
usuario de systemd (o inicio automático de sesión como alternativa), instala
el conector en `~/.local/share/appventas-print-bridge` y agrega un acceso de
desinstalación al menú de aplicaciones.

Se necesita Python 3 y el cliente CUPS (`lp`). En Ubuntu/Debian, si falta el
cliente, ejecuta `sudo apt install cups-client` y vuelve a iniciar el instalador.
La impresora predeterminada debe estar configurada en CUPS.

## Desinstalación

Busca **Desinstalar APPVentas Print Bridge** en el menú de aplicaciones. Esto
detiene y elimina el servicio, los archivos del conector y el acceso de menú.
No cambia la configuración de CUPS ni elimina impresoras del sistema.

## Datos y red

- Escucha únicamente en `127.0.0.1:17432`.
- Acepta solicitudes de los dominios de APPVentas usados por el conector Windows.
- Conserva el mismo protocolo `/status` y `/print` para que la app Flutter use
  el mismo flujo de receptor en ambos sistemas.
- Los recibos se guardan temporalmente en el directorio temporal del usuario,
  se envían a `lp` y se eliminan al finalizar el envío a la cola.
- No guarda recibos ni credenciales de Firebase.

## Versión

1.0.0


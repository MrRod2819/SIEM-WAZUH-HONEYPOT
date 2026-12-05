# 🍯 Honeypots + SIEM Wazuh: laboratorio de detección de intrusos

![Wazuh](https://img.shields.io/badge/SIEM-Wazuh%204.14-blue)
![Cowrie](https://img.shields.io/badge/Honeypot-Cowrie-orange)
![Python](https://img.shields.io/badge/Python-Flask%20%7C%20aiosmtpd-3776AB)
![Kali](https://img.shields.io/badge/Atacante-Kali%20Linux-557C94)
![VirtualBox](https://img.shields.io/badge/Lab-VirtualBox-183A61)

Laboratorio defensivo que despliega **cinco servicios señuelo** (SSH, login web, API con honeytoken, SMTP e IoT/Telnet) en una **DMZ aislada** y envía toda su telemetría a un **SIEM Wazuh** con **reglas de detección personalizadas**. Cada servicio se ataca de forma controlada desde Kali Linux y cada ataque queda trazado de punta a punta: *acción en Kali → registro JSON del señuelo → alerta en Wazuh*.

> Proyecto del curso de **Ciberseguridad** · Universidad de Lima · Facultad de Ingeniería · Sección 755 · Octubre 2026.
> Todo se ejecutó en máquinas virtuales propias, con datos y credenciales ficticias. **No se atacó infraestructura ajena.**

---

## 📌 Qué demuestra este proyecto

- Diseño de una **arquitectura segmentada** (DMZ / red interna / red de gestión) con `ip_forward = 0` para que un señuelo comprometido no pueda saltar al SIEM.
- **Cinco casos de uso** de engaño, cada uno con su ataque, su registro estructurado y sus reglas en Wazuh.
- **Reglas de correlación** por firma y por frecuencia (fuerza bruta, enumeración de rutas, inyección SQL, relay SMTP, descarga de payloads).
- **Honeytokens**: una credencial ficticia que nadie legítimo usa convierte cualquier uso en una alerta de alta confianza (MITRE ATT&CK **T1078**).
- Análisis de **riesgos, ética y límites** de operar honeypots.

## 🏗️ Arquitectura

```mermaid
flowchart LR
  subgraph DMZ["DMZ · 192.168.10.0/24"]
    K["Kali Linux<br/>192.168.10.30<br/>(atacante)"]
    H["HoneyPot (Ubuntu)<br/>192.168.10.10 / 192.168.20.10<br/>Cowrie · Flask · aiosmtpd · agente Wazuh"]
  end
  subgraph INT["Red interna · 192.168.20.0/24"]
    S["SIEM Wazuh<br/>192.168.20.20<br/>Indexer · Server · Dashboard"]
  end
  subgraph MGMT["Gestión · 192.168.56.0/24 (solo-anfitrión)"]
    A["Equipo anfitrión<br/>192.168.56.1"]
  end
  K -- "ataques controlados" --> H
  H -- "agente → 1514/1515 TCP<br/>(conexión iniciada por el honeypot)" --> S
  A -- "HTTPS 443 (dashboard)" --> S
```

| VM | SO | vCPU | RAM | Disco | Función |
|---|---|---|---|---|---|
| HoneyPot | Ubuntu Server | 2 | 1 GB | 25 GB | Cowrie (SSH/Telnet), servicios señuelo propios y agente Wazuh |
| SIEM | Ubuntu Server | 2 | 4 GB | 40 GB | Wazuh Indexer + Server + Dashboard |
| Kali | Kali Linux | 2 | 2 GB | 25 GB | Emulación de adversario |

**Aislamiento:** el HoneyPot es *dual-homed* con `net.ipv4.ip_forward = 0`; la DMZ no se enruta hacia la red interna. Prueba incluida: Kali llega al honeypot, pero un `ping` al SIEM tiene **100 % de pérdida**.

<p align="center"><img src="docs/images/00-arquitectura/01_diagrama_red.png" width="720" alt="Diagrama de red"></p>

<details>
<summary>📷 Evidencias de red y aislamiento</summary>

| | |
|---|---|
| <img src="docs/images/00-arquitectura/03_netplan_honeypot_ipforward0.png" width="360"> `ip_forward = 0` | <img src="docs/images/00-arquitectura/08_aislamiento_kali_no_alcanza_siem.png" width="360"> Kali alcanza al honeypot, no al SIEM |
| <img src="docs/images/00-arquitectura/06_netplan_siem.png" width="360"> Netplan del SIEM | <img src="docs/images/00-arquitectura/07_tres_vms_virtualbox.png" width="360"> Las 3 VMs en VirtualBox |

</details>

## 🧰 Stack

**Defensa:** Cowrie · Wazuh (Indexer / Server / Dashboard / agente) · Python 3 + Flask · aiosmtpd · iptables + netfilter-persistent
**Ofensiva (solo laboratorio):** Kali Linux · Nmap · Hydra · crunch · sqlmap · ffuf · curl · swaks · telnet

## 🎯 Casos de uso y resultados

| # | Señuelo | Puerto | Ataque desde Kali | Reglas Wazuh | Resultado observado |
|---|---|---|---|---|---|
| 1 | SSH con **Cowrie** | 22 → 2222 | crunch + Hydra, sesión interactiva | 100100–100104 | `root/toor123` hallada en ~8 s; **133 eventos** en Wazuh (fallos, login exitoso, comandos) |
| 2 | **Login web** falso (Flask) | 80 | sqlmap, ffuf, login manual | 100200–100203 | sqlmap: 147 respuestas `401` y 0 parámetros vulnerables (esperado: no hay BD real); ffuf: **4614 peticiones en 25 s** → 473 alertas de enumeración |
| 3 | **API REST + honeytoken** (Flask) | 8080 | curl con clave genérica y con el honeytoken | 100300–100301 | clave genérica → nivel 5; **honeytoken → nivel 12** + MITRE T1078 |
| 4 | **SpamTrap** SMTP (aiosmtpd) | 2525 | swaks / netcat | 100110–100115 | registro de HELO, MAIL FROM, RCPT TO y DATA; **100114** marca posible *open relay* |
| 5 | **Honeypot IoT** (Cowrie Telnet) | 23 → 2223 | Nmap, Hydra, comandos post-acceso | 100300–100305 | Hydra halló las **4 credenciales por defecto en < 25 s**; `wget`/`chmod +x` → **nivel 14** |

## 📁 Estructura del repositorio

```
├── scripts/                 # Servicios señuelo propios
│   ├── web_trap.py          #   Caso 2 · login web (Flask, :80)
│   ├── api_trap.py          #   Caso 3 · API honeytoken (Flask, :8080)
│   └── smtp_trap.py         #   Caso 4 · SpamTrap (aiosmtpd, :2525)
├── wazuh/rules/             # Reglas personalizadas (local_rules.xml), un archivo por caso
├── config/                  # cowrie.cfg, userdb.txt, bloques <localfile>, iptables/cron
├── attacks/comandos_kali.md # Comandos de ataque usados en las pruebas
└── docs/images/             # Diagramas UML y capturas de cada caso
```

## 🚀 Cómo reproducirlo (resumen)

1. **Red.** Crea las 3 VMs en VirtualBox con las redes de la tabla anterior (Netplan en HoneyPot y SIEM; NAT solo para instalar paquetes). Verifica `sysctl net.ipv4.ip_forward` → `0`. Ver [`config/network_and_redirects.sh`](config/network_and_redirects.sh).
2. **SIEM.** Instala Wazuh (Indexer, Server y Dashboard) en la VM SIEM. Panel por HTTPS desde el anfitrión: `https://192.168.56.101`.
3. **HoneyPot.** Instala Cowrie con un usuario dedicado (`cowrie`), aplica [`config/cowrie.cfg.snippet`](config/cowrie.cfg.snippet) y [`config/userdb.txt`](config/userdb.txt), redirige 22→2222 y 23→2223 con `iptables` y programa el arranque con `@reboot` en el crontab.
4. **Servicios señuelo.** `pip install flask aiosmtpd` y lanza los scripts de [`scripts/`](scripts/). Crea antes los logs con permisos de escritura (`/var/log/web_honeypot.json`, `/var/log/honeytoken_api.json`).
5. **Telemetría.** Instala el agente Wazuh en el HoneyPot y añade los bloques de [`config/ossec_localfile.xml`](config/ossec_localfile.xml) a su `ossec.conf`.
6. **Reglas.** Copia las reglas de [`wazuh/rules/`](wazuh/rules/) al `local_rules.xml` del SIEM, valida con `wazuh-analysisd -t` y reinicia `wazuh-manager`.
7. **Ataca (solo tu laboratorio).** Usa [`attacks/comandos_kali.md`](attacks/comandos_kali.md) y revisa las alertas en *Threat Hunting / Discover* (`wazuh-alerts-*`).

---

## 🔬 Detalle por caso de uso

### 1 · SSH con Cowrie
Cowrie emula una shell Linux (`svr04`, Debian) distinta del sistema real (Ubuntu 22.04). Registra cada credencial probada y cada comando tecleado, errores incluidos.

| Regla | Nivel | Evento |
|---|---|---|
| 100100 | 0 | Evento base de Cowrie (regla padre) |
| 100101 | 5 | Login fallido |
| 100102 | 10 | Login exitoso |
| 100103 | 12 | Comando ejecutado por el atacante |
| 100104 | 12 | Fuerza bruta: 8 fallos en 60 s desde la misma IP |

<p align="center">
<img src="docs/images/01-ssh-cowrie/03_crunch_hydra.png" width="48%">
<img src="docs/images/01-ssh-cowrie/04_sesion_ssh_shell_emulada.png" width="48%">
</p>
<p align="center"><img src="docs/images/01-ssh-cowrie/08_alertas_nivel12_100103.png" width="80%"></p>

### 2 · Login web señuelo + inyección SQL
`web_trap.py` simula un panel de administración sin base de datos. Clasifica cada POST (`webtrap.sqli` o `webtrap.login_attempt`, siempre `401`) y cada ruta inexistente (`webtrap.not_found`, `404`).

| Regla | Nivel | Evento |
|---|---|---|
| 100200 | 3 | Evento base del honeypot web |
| 100201 | 5 | Intento de login |
| 100202 | 12 | Inyección SQL detectada |
| 100203 | 10 | Enumeración: ≥ 10 peticiones en 30 s desde una IP |

<p align="center">
<img src="docs/images/02-web-sqli/07_login_senuelo.png" width="48%">
<img src="docs/images/02-web-sqli/15_alertas_100202_sqli.png" width="48%">
</p>
<p align="center">
<img src="docs/images/02-web-sqli/16_detalle_100202.png" width="48%">
<img src="docs/images/02-web-sqli/17_alertas_100203_enumeracion.png" width="48%">
</p>

El decodificador JSON extrae el *payload* (`123' ORDER BY 1693-- Grzl`), el `User-Agent` (`sqlmap/1.10.2#stable`, `Fuzz Faster U Fool`), la IP de origen y la respuesta `401`/`404`.

### 3 · Honeytokens en una API REST
Cualquier petición a cualquier ruta se registra (IP, método, ruta, `Authorization`) y responde `401`. Una clave genérica produce una alerta de interacción; **el honeytoken** produce una alerta crítica casi sin falsos positivos.

| Regla | Nivel | Evento |
|---|---|---|
| 100300 | 5 | Cualquier petición/sondeo al puerto 8080 |
| 100301 | 12 | Uso del honeytoken `Bearer Token4p1**` (MITRE T1078) |

<p align="center">
<img src="docs/images/03-honeytoken-api/04_script_api_trap.png" width="55%">
<img src="docs/images/03-honeytoken-api/11_wazuh_regla_100301.png" width="42%">
</p>

### 4 · SpamTrap (SMTP señuelo)
Servidor SMTP del dominio ficticio `acme-corp.local`. Marca `possible_relay=true` cuando ni remitente ni destinatario pertenecen a ese dominio.

| Regla | Nivel | Evento |
|---|---|---|
| 100111 | 5 | Conexión / HELO |
| 100112 | 7 | `MAIL FROM` |
| 100113 | 7 | `RCPT TO` |
| 100114 | 12 | Posible relay abierto |
| 100115 | 10 | Mensaje completo (`DATA`) con asunto |

**Dos problemas reales que se resolvieron** (y por qué se documentan): `handle_HELO` no actualizaba `session.host_name`, así que `MAIL FROM`/`RCPT TO` fallaban con `503 Error: send HELO first`; y `netcat` no sirve para probar `DATA` porque envía LF y SMTP exige CRLF, por lo que se pasó a `swaks`.

<p align="center">
<img src="docs/images/04-spamtrap-smtp/06_prueba_desde_kali_y_log.png" width="85%">
</p>

### 5 · Honeypot IoT (Telnet)
Cowrie atiende Telnet en 2223 (redirigido desde el 23) con credenciales por defecto típicas de cámaras y routers (`admin/admin`, `admin/1234`, `root/12345`, `root/xc3511`), distintas a las del caso SSH para poder separar ataques. Cada regla lleva `<protocol>telnet</protocol>` para no cruzarse con el caso 1.

| Regla | Nivel | Evento |
|---|---|---|
| 100300 | 3 | Conexión Telnet |
| 100301 | 7 | Login fallido |
| 100302 | 12 | Login con credencial por defecto |
| 100303 | 12 | Comando ejecutado (`whoami`, `uname -a`, `cat /proc/cpuinfo`) |
| 100304 | 14 | Descarga/ejecución (`wget`, `curl`, `tftp`, `chmod`, `busybox`) |
| 100305 | 12 | Fuerza bruta: 8 fallos en 60 s |

<p align="center">
<img src="docs/images/05-iot-telnet/07_hydra_telnet.png" width="48%">
<img src="docs/images/05-iot-telnet/14_resumen_alertas_por_regla.png" width="48%">
</p>
<p align="center"><img src="docs/images/05-iot-telnet/11_wget_chmod_alerta_100304.png" width="85%"></p>

> 📂 Todas las capturas (scripts, reglas, paneles, UML de cada caso) están en [`docs/images/`](docs/images/).

---

## ⚠️ Limitaciones y problemas conocidos (lo que *no* se demostró)

Los resultados salen de pruebas desde **una estación conocida y con escenarios definidos por el equipo**: no permiten estimar una tasa general de detección ni descartar falsos positivos en una red productiva. En concreto:

- **Fingerprinting:** Nmap identifica el puerto 23 como *"Cowrie Honeypot telnetd"*. Es una limitación conocida de los honeypots de interacción media; se asume porque las botnets IoT atacan en masa sin validar banners.
- **Regla 100104** (fuerza bruta SSH) quedó **configurada, pero sin captura específica** de su disparo; no se afirma como validada.
- **`wget` + `chmod +x`** se **detectaron**, pero la descarga no se completó dentro de Cowrie (error de resolución de nombres en el entorno emulado). Se prueba la detección del *intento*, no una descarga exitosa.
- **SpamTrap:** se valida el registro y la señal de relay, no el reenvío efectivo de correo a terceros.
- **IDs de reglas duplicados:** las reglas del caso 3 (honeytoken) y del caso 5 (IoT) usan **100300 y 100301** en ambos. Antes de desplegarlos juntos, renumera uno de los grupos (p. ej. honeytoken → 100400/100401) y actualiza el campo `rule.id` en los filtros del dashboard.
- **Scripts reconstruidos:** `smtp_trap.py` y las primeras líneas de `api_trap.py` se transcribieron de capturas; los bloques marcados `RECONSTRUIDO`/`NOTA` deben contrastarse con los originales de la VM.

## 🛡️ Riesgos y endurecimiento recomendado

Riesgos analizados: escape del entorno emulado, fingerprinting, saturación de logs/SIEM por ráfagas (ffuf/sqlmap), honeytokens que coincidan con credenciales reales, reglas obsoletas y fuga de información de infraestructura. Mejoras propuestas:

- Firewall con política `DROP` por defecto y solo los puertos señuelo abiertos (22, 23, 80, 8080, 25).
- Contenedores Docker con privilegios mínimos (cgroups, AppArmor/SELinux) para Cowrie y los señuelos.
- `logrotate` para los JSON de `/var/log` y afinado continuo de umbrales de frecuencia.
- *Active Response* de Wazuh para bloquear la IP origen ante `100301` o `100304`.
- Anti-fingerprinting (banners de versiones comerciales y parchadas), MFA/ACL para el panel y nuevos señuelos (MySQL/PostgreSQL, FTP/SFTP).

## ⚖️ Aviso ético y legal

Un honeypot en producción requiere **autorización formal** de la organización (legal/cumplimiento) y atención a la normativa de protección de datos (en Perú, Ley N.° 29733 y su reglamento). Los ataques de este repositorio están pensados **exclusivamente** para tu propio laboratorio aislado. No los uses contra sistemas que no te pertenezcan.

## 🤖 Uso de IA

Se usaron Google Gemini y Claude como asistentes técnicos para consultar sintaxis de Cowrie/Wazuh, depurar scripts y formular pruebas controladas. Las decisiones de arquitectura, la implementación, las pruebas y la validación de resultados las realizó el equipo.

## 👥 Autores

- Piero Sebastian León Del Villar
- Sebastian Vicente Solís Morales
- Matías Pajuelo Guevara
- Rodrigo Raúl Quicaño Alcántara

Curso de Ciberseguridad · Universidad de Lima · Lima, Perú · 2026

## 📚 Referencias

- Spitzner, L. (2003). *Honeypots: Tracking hackers.* Addison-Wesley.
- Provos, N., & Holz, T. (2007). *Virtual honeypots: From botnet tracking to intrusion detection.* Addison-Wesley.
- NIST (2020) y SANS Institute (2025): guías de segmentación y defensa en profundidad citadas en el informe.
- Documentación oficial de [Cowrie](https://github.com/cowrie/cowrie) y [Wazuh](https://documentation.wazuh.com/).

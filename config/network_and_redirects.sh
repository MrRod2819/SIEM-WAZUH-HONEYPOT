#!/usr/bin/env bash
# Resumen de comandos del laboratorio (HoneyPot). Ejecutar con sudo. Revisar antes de usar.

# --- Aislamiento: el HoneyPot es dual-homed y NO enruta entre DMZ e interna ---
sudo sysctl net.ipv4.ip_forward           # debe devolver: net.ipv4.ip_forward = 0
# Netplan (/etc/netplan/50-cloud-init.yaml): enp0s8 = 192.168.10.10/24 (DMZ),
# enp0s9 = 192.168.20.10/24 (interna); enp0s3 = NAT solo para instalar paquetes.
# SIEM: enp0s8 = 192.168.20.20/24, enp0s9 = 192.168.56.101 (DHCP, use-routes: false), permisos 600.

# --- Redirección de puertos hacia Cowrie (solo interfaz DMZ) ---
sudo iptables -t nat -A PREROUTING -i enp0s8 -p tcp --dport 22 -j REDIRECT --to-ports 2222
sudo iptables -t nat -A PREROUTING -i enp0s8 -p tcp --dport 23 -j REDIRECT --to-ports 2223
sudo netfilter-persistent save            # persistir tras reinicios
sudo iptables -t nat -L PREROUTING -n     # verificar

# --- Arranque automático de Cowrie (crontab del usuario "cowrie") ---
# @reboot cd /home/cowrie/cowrie && . cowrie-env/bin/activate && cowrie start

# --- Verificaciones ---
sudo ss -tlnp | grep -E '2222|2223'       # Cowrie escuchando en ambos puertos
sudo systemctl is-active wazuh-agent      # active
# En el SIEM:
sudo /var/ossec/bin/wazuh-analysisd -t    # valida la sintaxis de local_rules.xml
sudo /var/ossec/bin/agent_control -l      # el agente HoneyPot (ID 001) debe estar Active

#!/usr/bin/env bash
set -u

# Ejecutar desde una terminal fuera de sudo, por ejemplo:
# bash docs/pruebas/seguridad/ejecutar_evidencias_seguridad.sh

BASE_DIR="$(cd "$(dirname "$0")/../../../.." && pwd)"
OUT="$BASE_DIR/docs/pruebas/seguridad/evidencias"
mkdir -p "$OUT"

run_root() {
    local name="$1"
    shift
    echo "Ejecutando $name con permisos de administrador..."
    sudo bash -c 'printf "Fecha: %s\nComando: %s\n\n" "$(date --iso-8601=seconds)" "$1"; shift; "$@"' bash "$*" "$@" 2>&1 | tee "$OUT/$name.txt"
}

run_user() {
    local name="$1"
    shift
    {
        printf 'Fecha: %s\nComando: %s\n\n' "$(date --iso-8601=seconds)" "$*"
        "$@"
    } 2>&1 | tee "$OUT/$name.txt"
}

run_root ufw_estado sh -c 'ufw status verbose; ufw status numbered'
run_root ufw_reglas sh -c 'iptables -S; iptables -L -n -v'
run_root fail2ban_status sh -c 'systemctl is-active fail2ban || true; fail2ban-client status || true; fail2ban-client status sshd || true'
run_root suricata_estado sh -c 'systemctl is-active suricata || true; suricata -T -c /etc/suricata/suricata.yaml || true; suricata --build-info | head -30'
run_root suricata_reglas sh -c 'suricata -r /dev/null -c /etc/suricata/suricata.yaml 2>&1 | grep -E "loaded|rule" | head -20 || true'
run_root ssh_config sh -c 'sshd -T | grep -E "passwordauthentication|permitrootlogin|pubkeyauthentication|authenticationmethods"'
run_root ssh_servicio sh -c 'systemctl is-active ssh || systemctl is-active sshd || true; ss -ltnp | grep -E ":22 " || true'
run_root nmap_localhost sh -c 'nmap -sV -Pn --reason 127.0.0.1'
run_root nmap_servicios sh -c 'nmap -sV -Pn 127.0.0.1 -p 22,80,443,8000,8080,8443,8444,5432,5433'
run_root docker_estado sh -c 'docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"; docker compose ps'
run_user tcpdump_10s timeout 10 tcpdump -ni any -s 0 -w "$OUT/tcpdump.pcap"
run_user arquitectura_red ip -br address
run_user rutas_red ip route
run_user servicios_activos sh -c 'systemctl --type=service --state=running | grep -E "ssh|ufw|fail2ban|suricata|docker" || true'

cat > "$OUT/INSTRUCCIONES.txt" <<EOF
Evidencias generadas: $OUT

Para repetir una prueba individual:
  sudo ufw status verbose
  sudo fail2ban-client status sshd
  sudo systemctl status suricata
  sudo nmap -sV -Pn --reason 127.0.0.1
  sudo timeout 10 tcpdump -ni any -w evidencia.pcap

OWASP ZAP:
  bash /home/deriker/Documents/proyecto\ final/E-SIIMA1/configuracion-compañero/container-security/run_zap.sh

RSA/SHA-256:
  openssl genpkey -algorithm RSA -out /tmp/esimma_rsa_private.pem -pkeyopt rsa_keygen_bits:2048
  openssl rsa -in /tmp/esimma_rsa_private.pem -pubout -out /tmp/esimma_rsa_public.pem
  echo "mensaje firmado" > /tmp/esimma_original.txt
  openssl dgst -sha256 -sign /tmp/esimma_rsa_private.pem -out /tmp/esimma_mensaje.sig /tmp/esimma_original.txt
  openssl dgst -sha256 -verify /tmp/esimma_rsa_public.pem -signature /tmp/esimma_mensaje.sig /tmp/esimma_original.txt | tee $OUT/rsa_verificacion.txt
  cp /tmp/esimma_original.txt /tmp/esimma_modificado.txt
  echo "modificado" >> /tmp/esimma_modificado.txt
  openssl dgst -sha256 -verify /tmp/esimma_rsa_public.pem -signature /tmp/esimma_mensaje.sig /tmp/esimma_modificado.txt | tee $OUT/rsa_modificado.txt || true

Fecha de generación: $(date --iso-8601=seconds)
EOF

echo "Evidencias guardadas en: $OUT"

#!/usr/bin/env bash
# ==============================================================================
# Generador de Autoridad Certificadora (CA) y Certificados X.509 (TLS 1.2 / 1.3)
# Issue #31 [EF-DEVOPS] — E-SIIMA Killer (E-SIIMA 3) — UAA
# Uso: bash devops/tls/generate_certs.sh
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CERT_DIR="${SCRIPT_DIR}/certs"
mkdir -p "${CERT_DIR}"

echo "[TLS] Generando certificados X.509 con SAN para infraestructura distribuida E-SIIMA Killer..."

# 1. Crear configuracion OpenSSL con Subject Alternative Names (SAN) para todos los nodos
cat > "${CERT_DIR}/san.cnf" <<'EOF'
[req]
default_bits       = 2048
distinguished_name = req_distinguished_name
req_extensions     = v3_req
prompt             = no

[req_distinguished_name]
C  = MX
ST = Aguascalientes
L  = Aguascalientes
O  = UAA-ESIIMA-Killer-Synthetic
OU = Infraestructura-Distribuida
CN = esimma-killer.local

[v3_req]
basicConstraints = CA:FALSE
keyUsage         = critical, digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth, clientAuth
subjectAltName   = @alt_names

[alt_names]
DNS.1 = localhost
DNS.2 = esimma-killer.local
DNS.3 = nginx-tls-gateway
DNS.4 = api
DNS.5 = postgres-central
DNS.6 = postgres-sur-remoto
DNS.7 = mongodb
IP.1  = 127.0.0.1
IP.2  = 10.200.0.1
IP.3  = 10.200.0.2
EOF

# 2. Generar Autoridad Certificadora (CA) institucional sintetica
openssl genrsa -out "${CERT_DIR}/ca.key" 4096
openssl req -x509 -new -nodes \
  -key "${CERT_DIR}/ca.key" \
  -sha256 -days 365 \
  -subj "/C=MX/ST=Aguascalientes/L=Aguascalientes/O=UAA-ESIIMA-Killer-CA/CN=ESIIMA-Killer-Root-CA" \
  -out "${CERT_DIR}/ca.crt"

# 3. Generar llave privada y CSR del servidor / nodos distribuidos
openssl genrsa -out "${CERT_DIR}/server.key" 2048
openssl req -new \
  -key "${CERT_DIR}/server.key" \
  -out "${CERT_DIR}/server.csr" \
  -config "${CERT_DIR}/san.cnf"

# 4. Firmar certificado del servidor con la CA y extensiones SAN
openssl x509 -req \
  -in "${CERT_DIR}/server.csr" \
  -CA "${CERT_DIR}/ca.crt" \
  -CAkey "${CERT_DIR}/ca.key" \
  -CAcreateserial \
  -out "${CERT_DIR}/server.crt" \
  -days 365 -sha256 \
  -extfile "${CERT_DIR}/san.cnf" \
  -extensions v3_req

# 5. Generar bundle PEM combinado para MongoDB (--tlsCertificateKeyFile)
cat "${CERT_DIR}/server.crt" "${CERT_DIR}/server.key" > "${CERT_DIR}/server.pem"

# 6. Permisos estrictos sobre llaves privadas (Principio de minimo privilegio)
chmod 600 "${CERT_DIR}/ca.key" "${CERT_DIR}/server.key" "${CERT_DIR}/server.pem"
chmod 644 "${CERT_DIR}/ca.crt" "${CERT_DIR}/server.crt"
rm -f "${CERT_DIR}/server.csr" "${CERT_DIR}/san.cnf"

echo "[TLS] Certificados generados correctamente en: ${CERT_DIR}"
openssl x509 -in "${CERT_DIR}/server.crt" -noout -subject -issuer -dates

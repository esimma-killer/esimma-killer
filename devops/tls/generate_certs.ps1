# ==============================================================================
# Generador de Certificados TLS/HTTPS para Windows (PowerShell + OpenSSL)
# Issue #31 [EF-DEVOPS] — E-SIIMA Killer (E-SIIMA 3)
# Uso: .\devops\tls\generate_certs.ps1
# ==============================================================================
$ErrorActionPreference = "Stop"

$CertDir = Join-Path $PSScriptRoot "certs"
New-Item -ItemType Directory -Force -Path $CertDir | Out-Null

$SanPath = Join-Path $CertDir "san.cnf"
$SanContent = @"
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
"@
Set-Content -Path $SanPath -Value $SanContent -Encoding ASCII

$CaKey = Join-Path $CertDir "ca.key"
$CaCrt = Join-Path $CertDir "ca.crt"
$SrvKey = Join-Path $CertDir "server.key"
$SrvCsr = Join-Path $CertDir "server.csr"
$SrvCrt = Join-Path $CertDir "server.crt"
$SrvPem = Join-Path $CertDir "server.pem"

openssl genrsa -out $CaKey 4096
openssl req -x509 -new -nodes -key $CaKey -sha256 -days 365 -subj "/C=MX/ST=Aguascalientes/L=Aguascalientes/O=UAA-ESIIMA-Killer-CA/CN=ESIIMA-Killer-Root-CA" -out $CaCrt
openssl genrsa -out $SrvKey 2048
openssl req -new -key $SrvKey -out $SrvCsr -config $SanPath
openssl x509 -req -in $SrvCsr -CA $CaCrt -CAkey $CaKey -CAcreateserial -out $SrvCrt -days 365 -sha256 -extfile $SanPath -extensions v3_req

# Bundle PEM combinado para MongoDB (--tlsCertificateKeyFile) sin BOM
$PemContent = (Get-Content -Raw -Path $SrvCrt) + (Get-Content -Raw -Path $SrvKey)
[System.IO.File]::WriteAllText($SrvPem, $PemContent, [System.Text.UTF8Encoding]::new($false))

Remove-Item -Force -ErrorAction SilentlyContinue $SrvCsr, $SanPath
Write-Output "[TLS] Certificados generados en: $CertDir"

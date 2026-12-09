#!/usr/bin/env bash
set -euo pipefail

TMPDIR=$(mktemp -d)
trap 'rm -rf "$TMPDIR"' EXIT

MESSAGE="$TMPDIR/mensaje.txt"
MODIFIED="$TMPDIR/mensaje-modificado.txt"
PRIVATE="$TMPDIR/private.pem"
PUBLIC="$TMPDIR/public.pem"
SIGNATURE="$TMPDIR/mensaje.sig"

echo 'integridad-esimma-cifrado-replica' > "$MESSAGE"
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out "$PRIVATE" >/dev/null 2>&1
openssl pkey -in "$PRIVATE" -pubout -out "$PUBLIC" >/dev/null 2>&1
openssl dgst -sha256 -sign "$PRIVATE" -out "$SIGNATURE" "$MESSAGE"

printf 'Archivo original: '
openssl dgst -sha256 -verify "$PUBLIC" -signature "$SIGNATURE" "$MESSAGE"

echo 'contenido-modificado' > "$MODIFIED"
if openssl dgst -sha256 -verify "$PUBLIC" -signature "$SIGNATURE" "$MODIFIED" >/dev/null 2>&1; then
  echo 'Archivo modificado: rechazo fallido'
  exit 1
else
  echo 'Archivo modificado: firma rechazada correctamente'
fi

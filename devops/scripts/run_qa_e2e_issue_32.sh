#!/usr/bin/env bash
# ==============================================================================
# Runner QA Extremo a Extremo, Concurrencia y Multiplataforma — Issue #32 [EF-QA]
# E-SIIMA Killer (E-SIIMA 3) — UAA
#
# Uso: bash devops/scripts/run_qa_e2e_issue_32.sh
# ==============================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

echo "=== [1/4] QA Backend: Concurrencia, Resiliencia, Consistencia y E2E (Pytest) ==="
(
  cd "${ROOT_DIR}/backend"
  ruff check .
  ruff format --check .
  bandit -c pyproject.toml -r src/
  pytest tests/test_qa_e2e_resilience_issue_32.py -v
  pytest --cov=src --cov-fail-under=60
)

echo "=== [2/4] QA Flutter: Analisis estatico y suite E2E multiplataforma ==="
if command -v flutter >/dev/null 2>&1; then
  (
    cd "${ROOT_DIR}/frontend"
    flutter pub get
    flutter analyze
    flutter test test/qa_e2e_multiplataforma_issue_32_test.dart
    flutter test
    echo "=== [3/4] Compilacion Web Release y Ejecutable Desktop ==="
    flutter build web --release --no-web-resources-cdn
    if [[ "$(uname -s)" == "Linux" ]] && command -v cmake >/dev/null 2>&1 && command -v ninja >/dev/null 2>&1; then
      flutter config --enable-linux-desktop
      flutter build linux --release
    fi
  )
else
  echo "[INFO] Flutter SDK no instalado en host; ejecutar en contenedor ghcr.io/cirruslabs/flutter:stable."
fi

echo "=== [4/4] Verificacion de manifiestos Docker Compose ==="
if command -v docker >/dev/null 2>&1; then
  docker compose -f "${ROOT_DIR}/docker-compose.yml" config -q
  docker compose -f "${ROOT_DIR}/docker-compose.distributed.yml" config -q
  echo "[OK] Manifiestos Docker Compose validos."
fi

echo "=== QA_ISSUE_32_COMPLETADO ==="

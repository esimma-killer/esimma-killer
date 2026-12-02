"""Pruebas del bloqueo progresivo aplicado al inicio de sesion."""

from datetime import UTC, datetime, timedelta

from src.security.rate_limit import LoginRateLimiter


def test_bloqueo_progresivo_y_limpieza_por_clave() -> None:
    ahora = datetime(2026, 12, 1, 10, 0, tzinfo=UTC)
    limiter = LoginRateLimiter(
        max_intentos=2,
        bloqueo_base_segundos=30,
        bloqueo_maximo_segundos=120,
        reloj=lambda: ahora,
    )
    clave = "127.0.0.1|alumno.central@edu.uaa.mx"

    assert limiter.segundos_bloqueo(clave) == 0
    assert limiter.registrar_fallo(clave) == 0
    assert limiter.registrar_fallo(clave) == 30
    assert limiter.segundos_bloqueo(clave) == 30

    ahora += timedelta(seconds=31)
    assert limiter.segundos_bloqueo(clave) == 0
    assert limiter.registrar_fallo(clave) == 0
    assert limiter.registrar_fallo(clave) == 60

    limiter.limpiar(clave)
    assert limiter.segundos_bloqueo(clave) == 0

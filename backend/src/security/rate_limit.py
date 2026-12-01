"""Control de intentos fallidos y bloqueo progresivo para el login."""

from collections.abc import Callable
from dataclasses import dataclass
from datetime import UTC, datetime, timedelta


@dataclass
class _EstadoIntento:
    """Cuenta los fallos y el bloqueo vigente de una clave IP-correo."""

    intentos: int = 0
    bloqueado_hasta: datetime | None = None
    ciclos: int = 0


class LoginRateLimiter:
    """Aplica un bloqueo progresivo en memoria a los intentos de login."""

    def __init__(
        self,
        max_intentos: int = 5,
        bloqueo_base_segundos: int = 30,
        bloqueo_maximo_segundos: int = 900,
        reloj: Callable[[], datetime] | None = None,
    ) -> None:
        self._max_intentos = max_intentos
        self._bloqueo_base_segundos = bloqueo_base_segundos
        self._bloqueo_maximo_segundos = bloqueo_maximo_segundos
        self._reloj = reloj or (lambda: datetime.now(UTC))
        self._estados: dict[str, _EstadoIntento] = {}

    # Devuelve los segundos restantes de bloqueo o cero si la clave esta libre
    def segundos_bloqueo(self, clave: str) -> int:
        estado = self._estados.get(clave)
        if estado is None or estado.bloqueado_hasta is None:
            return 0

        restante = (estado.bloqueado_hasta - self._reloj()).total_seconds()
        if restante <= 0:
            estado.bloqueado_hasta = None
            return 0
        return max(1, int(restante + 0.999))

    # Registra un fallo y devuelve la duracion del bloqueo si se alcanzo el limite
    def registrar_fallo(self, clave: str) -> int:
        estado = self._estados.setdefault(clave, _EstadoIntento())
        estado.intentos += 1
        if estado.intentos < self._max_intentos:
            return 0

        duracion = min(
            self._bloqueo_base_segundos * (2**estado.ciclos),
            self._bloqueo_maximo_segundos,
        )
        estado.bloqueado_hasta = self._reloj() + timedelta(seconds=duracion)
        estado.ciclos += 1
        estado.intentos = 0
        return duracion

    # Reinicia el contador de una clave tras un inicio de sesion exitoso
    def limpiar(self, clave: str) -> None:
        self._estados.pop(clave, None)

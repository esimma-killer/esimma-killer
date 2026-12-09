"""Repositorio de autenticacion respaldado por los shards PostgreSQL."""

from __future__ import annotations

import psycopg

from src.core.config import get_settings
from src.security.models import AuthUser


def _buscar_en_shard(
    dsn: str, correo: str | None = None, user_id: str | int | None = None
) -> dict | None:
    with psycopg.connect(dsn, connect_timeout=5) as connection:
        if correo is not None:
            row = connection.execute(
                """
                SELECT u.id_usuario, u.correo_institucional, u.password_hash,
                       u.rol, u.activo,
                       COALESCE(a.id_campus, p.id_campus) AS id_campus,
                       COALESCE(a.nombre_completo, p.nombre_completo, '') AS nombre,
                       a.matricula AS matricula
                FROM usuarios u
                LEFT JOIN alumnos a ON a.id_usuario=u.id_usuario
                LEFT JOIN profesores_publico p ON p.id_usuario=u.id_usuario
                WHERE u.correo_institucional=%s
                LIMIT 1
                """,
                (correo.strip().lower(),),
            ).fetchone()
        elif user_id is not None:
            user_value = str(user_id).strip()
            row = connection.execute(
                """
                SELECT u.id_usuario, u.correo_institucional, u.password_hash,
                       u.rol, u.activo,
                       COALESCE(a.id_campus, p.id_campus) AS id_campus,
                       COALESCE(a.nombre_completo, p.nombre_completo, '') AS nombre,
                       a.matricula AS matricula
                FROM usuarios u
                LEFT JOIN alumnos a ON a.id_usuario=u.id_usuario
                LEFT JOIN profesores_publico p ON p.id_usuario=u.id_usuario
                WHERE u.id_usuario::text=%s
                   OR a.matricula=%s
                LIMIT 1
                """,
                (user_value, user_value),
            ).fetchone()
        else:
            return None

        if row is None:
            return None
        rol = str(row[3])
        nombre = str(row[6] or "")
        if rol == "coordinador":
            nombre = nombre or "Coordinador"
        return {
            "id_usuario": str(row[0]),
            "correo_institucional": str(row[1]),
            "password_hash": str(row[2]),
            "rol": rol,
            "activo": bool(row[4]),
            "id_campus": int(row[5]) if row[5] is not None else None,
            "nombre": nombre,
            "matricula": str(row[7]) if row[7] is not None else None,
        }


def find_auth_user(correo: str) -> AuthUser | None:
    settings = get_settings()
    normalized = correo.strip().lower()
    for dsn in (settings.shard_central_dsn, settings.shard_sur_dsn):
        try:
            row = _buscar_en_shard(dsn, correo=normalized)
        except psycopg.Error:
            continue
        if row is not None:
            return AuthUser(**row)
    return None


def find_auth_user_by_id(user_id: str) -> AuthUser | None:
    settings = get_settings()
    normalized = str(user_id).strip()
    if not normalized:
        return None
    for dsn in (settings.shard_central_dsn, settings.shard_sur_dsn):
        try:
            row = _buscar_en_shard(dsn, user_id=normalized)
        except psycopg.Error:
            continue
        if row is not None:
            return AuthUser(**row)
    return None

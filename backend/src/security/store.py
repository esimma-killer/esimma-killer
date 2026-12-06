"""Repositorio de autenticacion respaldado por los shards PostgreSQL."""

from __future__ import annotations

import psycopg

from src.core.config import get_settings
from src.security.models import AuthUser


def _buscar_en_shard(
    dsn: str, correo: str | None = None, user_id: int | None = None
) -> dict | None:
    with psycopg.connect(dsn, connect_timeout=5) as connection:
        if correo is not None:
            filtro = "u.correo_institucional=%s"
            parametro: object = correo.strip().lower()
        elif user_id is not None:
            filtro = "u.id_usuario=%s"
            parametro = user_id
        else:
            return None

        row = connection.execute(
            f"""
            SELECT u.id_usuario, u.correo_institucional, u.password_hash,
                   u.rol, u.activo,
                   COALESCE(a.id_campus, p.id_campus) AS id_campus,
                   COALESCE(a.nombre_completo, p.nombre_completo, '') AS nombre
            FROM usuarios u
            LEFT JOIN alumnos a ON a.id_usuario=u.id_usuario
            LEFT JOIN profesores_publico p ON p.id_usuario=u.id_usuario
            WHERE {filtro}
            LIMIT 1
            """,
            (parametro,),
        ).fetchone()

        if row is None:
            return None
        return {
            "id_usuario": str(row[0]),
            "correo_institucional": str(row[1]),
            "password_hash": str(row[2]),
            "rol": str(row[3]),
            "activo": bool(row[4]),
            "id_campus": int(row[5]) if row[5] is not None else None,
            "nombre": str(row[6] or ""),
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
    try:
        numeric_id = int(user_id)
    except ValueError:
        return None
    for dsn in (settings.shard_central_dsn, settings.shard_sur_dsn):
        try:
            row = _buscar_en_shard(dsn, user_id=numeric_id)
        except psycopg.Error:
            continue
        if row is not None:
            return AuthUser(**row)
    return None

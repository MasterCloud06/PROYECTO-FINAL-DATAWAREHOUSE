"""Funciones comunes de los notebooks de minería de ÁMBAR (INF432).

- Conexión segura al data warehouse: servidor, base y credenciales salen solo de
  variables de entorno (archivo .env en la raíz del repositorio, excluido de git).
  Por defecto usa autenticación integrada de Windows (sin contraseña) y cifrado TLS.
- Lectura de la capa Oro por convención: leer_oro rechaza las consultas que nombran los esquemas
  bronze, silver o control (también entre corchetes o comillas). Es una ayuda contra errores, no un
  control de seguridad: la conexión usa la misma identidad que carga el DW. Un aislamiento real
  necesitaría un usuario de base de datos con permisos solo sobre el esquema gold.
- Escritura re-ejecutable de resultados en la capa Oro: cada modelo borra lo que
  escribió antes y vuelve a insertar, dentro de una transacción.
- Métricas de evaluación con las mismas fórmulas que documenta gold.dim_metrica.
"""
from __future__ import annotations

import json
import os
import re
import urllib.parse
from datetime import date
from pathlib import Path

import numpy as np
import pandas as pd
from dotenv import load_dotenv
from sqlalchemy import create_engine, text
from sqlalchemy.engine import Engine

RAIZ = Path(__file__).resolve().parent.parent
load_dotenv(RAIZ / ".env")          # si no existe, se usan las variables del sistema o los valores por defecto
SEMILLA = 42

# ----------------------------------------------------------------- conexión
def cadena_odbc() -> str:
    """Cadena ODBC armada solo con variables de entorno (ver .env.example)."""
    driver = os.getenv("AMBAR_SQL_DRIVER", "ODBC Driver 17 for SQL Server")
    servidor = os.getenv("AMBAR_SQL_SERVER", r".\SQLEXPRESS")
    base = os.getenv("AMBAR_SQL_DATABASE", "DW_AMBAR")
    usuario = os.getenv("AMBAR_SQL_USER", "").strip()
    confiar = os.getenv("AMBAR_SQL_TRUST_CERT", "yes")   # 'no' en un servidor con certificado de una CA
    partes = [f"DRIVER={{{driver}}}", f"SERVER={servidor}", f"DATABASE={base}",
              "Encrypt=yes", f"TrustServerCertificate={confiar}"]
    if usuario:
        clave = os.getenv("AMBAR_SQL_PASSWORD", "").replace("}", "}}")
        partes += [f"UID={usuario}", f"PWD={{{clave}}}"]
    else:
        partes.append("Trusted_Connection=yes")
    return ";".join(partes) + ";"


_motor: Engine | None = None


def motor() -> Engine:
    """Motor SQLAlchemy reutilizable; falla con un mensaje claro si no hay conexión."""
    global _motor
    if _motor is None:
        url = "mssql+pyodbc:///?odbc_connect=" + urllib.parse.quote_plus(cadena_odbc())
        candidato = create_engine(url, fast_executemany=True)
        try:
            with candidato.connect() as c:
                c.execute(text("SELECT 1"))
        except Exception as e:  # noqa: BLE001 - se re-lanza con contexto
            raise ConnectionError(
                "No se pudo conectar al data warehouse. Revise AMBAR_SQL_SERVER y AMBAR_SQL_DATABASE "
                "en el archivo .env (plantilla: .env.example) y que la base DW_AMBAR esté cargada "
                "(sql/ejecutar_todo.sql).") from e
        _motor = candidato
    return _motor


# ----------------------------------------------------------------- lectura (solo Oro)
_ESQUEMA_PROHIBIDO = re.compile(r'\b(bronze|silver|control)\b[\]"`]?\s*\.', re.IGNORECASE)   # control., [control]., "control".


def leer_oro(sql: str, **parametros) -> pd.DataFrame:
    """Ejecuta una consulta de lectura sobre la capa Oro y devuelve un DataFrame (ver la advertencia del módulo)."""
    if _ESQUEMA_PROHIBIDO.search(sql):
        raise ValueError("Los modelos solo pueden leer la capa Oro (esquema gold).")
    with motor().connect() as c:
        return pd.read_sql(text(sql), c, params=parametros)


# ----------------------------------------------------------------- escritura en Oro
def _a_fecha_key(fecha) -> int:
    f = pd.Timestamp(fecha)
    return f.year * 10000 + f.month * 100 + f.day


def registrar_modelo(codigo: str, algoritmo: str, decision: str, descripcion: str, parametros: dict,
                     datos_entrada: str, desde, hasta, es_elegido: bool = False) -> int:
    """Alta o actualización del modelo en gold.dim_modelo; devuelve su modelo_key."""
    datos = dict(codigo=codigo, algoritmo=algoritmo, decision=decision, descripcion=descripcion,
                 parametros=json.dumps(parametros, ensure_ascii=False, default=str),
                 datos_entrada=datos_entrada, desde=pd.Timestamp(desde).date(),
                 hasta=pd.Timestamp(hasta).date(), elegido=int(es_elegido))
    with motor().begin() as c:
        c.execute(text("""
            MERGE gold.dim_modelo AS t
            USING (SELECT :codigo AS modelo_codigo) AS s ON t.modelo_codigo = s.modelo_codigo
            WHEN MATCHED THEN UPDATE SET algoritmo = :algoritmo, decision = :decision, descripcion = :descripcion,
                 parametros = :parametros, datos_entrada = :datos_entrada, entrenado_desde = :desde,
                 entrenado_hasta = :hasta, es_elegido = :elegido, entrenado_en = SYSDATETIME()
            WHEN NOT MATCHED THEN INSERT (modelo_codigo, algoritmo, decision, descripcion, parametros, datos_entrada,
                 entrenado_desde, entrenado_hasta, es_elegido)
                 VALUES (:codigo, :algoritmo, :decision, :descripcion, :parametros, :datos_entrada, :desde, :hasta, :elegido);
        """), datos)
        return int(c.execute(text("SELECT modelo_key FROM gold.dim_modelo WHERE modelo_codigo = :c"),
                             {"c": codigo}).scalar_one())


def marcar_elegido(decision: str, codigo: str) -> None:
    """Deja un solo modelo elegido por decisión."""
    with motor().begin() as c:
        c.execute(text("UPDATE gold.dim_modelo SET es_elegido = CASE WHEN modelo_codigo = :c THEN 1 ELSE 0 END "
                       "WHERE decision = :d"), {"c": codigo, "d": decision})


def _reemplazar(c, tabla: str, modelo_key: int, df: pd.DataFrame) -> int:
    """Borra lo que el modelo escribió antes en la tabla y vuelve a insertar (re-ejecutable)."""
    c.execute(text(f"DELETE FROM gold.{tabla} WHERE modelo_key = :m"), {"m": modelo_key})
    if len(df):
        df.assign(modelo_key=modelo_key).to_sql(tabla, c, schema="gold", if_exists="append", index=False)
    return len(df)


def guardar_metricas(modelo_key: int, filas: list[tuple[str, str, str, float]]) -> int:
    """filas: (metrica_codigo, conjunto, corte, valor) -> gold.fact_metrica_modelo."""
    df = pd.DataFrame(filas, columns=["metrica_codigo", "conjunto", "corte", "valor"]).dropna(subset=["valor"])
    with motor().begin() as c:
        claves = dict(c.execute(text("SELECT metrica_codigo, metrica_key FROM gold.dim_metrica")).fetchall())
        faltan = set(df.metrica_codigo) - set(claves)
        if faltan:
            raise KeyError(f"Métricas no definidas en gold.dim_metrica: {sorted(faltan)}")
        df["metrica_key"] = df.metrica_codigo.map(claves)
        return _reemplazar(c, "fact_metrica_modelo", modelo_key,
                           df[["metrica_key", "conjunto", "corte", "valor"]].astype({"valor": float}))


def guardar_pronostico(modelo_key: int, serie_codigo: str, df: pd.DataFrame) -> int:
    """df: semana, tramo, valor_real, pronostico, limite_inf_95, limite_sup_95 -> gold.fact_pronostico."""
    with motor().begin() as c:
        serie_key = c.execute(text("SELECT serie_key FROM gold.dim_serie WHERE serie_codigo = :s"),
                              {"s": serie_codigo}).scalar_one()
        salida = pd.DataFrame({
            "serie_key": serie_key,
            "fecha_key": df["semana"].map(_a_fecha_key),
            "tramo": df["tramo"],
            "valor_real": df["valor_real"],
            "pronostico": df["pronostico"],
            "limite_inf_95": df.get("limite_inf_95"),
            "limite_sup_95": df.get("limite_sup_95"),
        })
        return _reemplazar(c, "fact_pronostico", modelo_key, salida)


def guardar_segmentos(modelo_key: int, modelo_codigo: str, segmentos: pd.DataFrame, asignacion: pd.DataFrame) -> int:
    """segmentos: cluster_id, segmento, descripcion, nivel_servicio -> gold.dim_segmento.
    asignacion: tienda_key, cluster_id (NaN = sin segmento), fecha_corte, variables -> gold.fact_segmento_tienda."""
    with motor().begin() as c:
        c.execute(text("DELETE FROM gold.fact_segmento_tienda WHERE modelo_key = :m"), {"m": modelo_key})
        c.execute(text("DELETE FROM gold.dim_segmento WHERE modelo_codigo = :c"), {"c": modelo_codigo})
        segmentos.assign(modelo_codigo=modelo_codigo).to_sql("dim_segmento", c, schema="gold",
                                                             if_exists="append", index=False)
        claves = dict(c.execute(text("SELECT cluster_id, segmento_key FROM gold.dim_segmento WHERE modelo_codigo = :c"),
                                {"c": modelo_codigo}).fetchall())
        df = asignacion.copy()
        df["segmento_key"] = df.pop("cluster_id").map(claves).fillna(-1).astype(int)
        df["fecha_corte_key"] = df.pop("fecha_corte").map(_a_fecha_key)
        return _reemplazar(c, "fact_segmento_tienda", modelo_key, df)


def guardar_riesgo(modelo_key: int, df: pd.DataFrame) -> int:
    """df: tienda_key, fecha_corte, conjunto, probabilidad, prediccion, real_observado, regla -> gold.fact_riesgo_tienda."""
    with motor().begin() as c:
        niveles = pd.read_sql(text("SELECT nivel_riesgo_key, prob_desde, prob_hasta FROM gold.dim_nivel_riesgo "
                                   "WHERE nivel_riesgo_key <> -1"), c)
        salida = df.copy()
        p = salida["probabilidad"].round(4)
        salida["nivel_riesgo_key"] = -1
        for n in niveles.itertuples():
            salida.loc[(p >= float(n.prob_desde)) & (p <= float(n.prob_hasta)), "nivel_riesgo_key"] = n.nivel_riesgo_key
        salida["fecha_corte_key"] = salida.pop("fecha_corte").map(_a_fecha_key)
        salida["probabilidad"] = p
        return _reemplazar(c, "fact_riesgo_tienda", modelo_key, salida)


# ----------------------------------------------------------------- métricas
def metricas_pronostico(real, pred, inf=None, sup=None) -> dict[str, float]:
    """MAE, RMSE, MAPE, WAPE, sesgo % y cobertura del intervalo del 95 %."""
    y, f = np.asarray(real, float), np.asarray(pred, float)
    e = y - f
    m = {"MAE": np.mean(np.abs(e)),
         "RMSE": np.sqrt(np.mean(e ** 2)),
         "MAPE": np.mean(np.abs(e) / np.abs(y)) * 100 if np.all(y != 0) else np.nan,   # indefinido con ceros
         "WAPE": np.sum(np.abs(e)) / np.sum(np.abs(y)) * 100,
         "SESGO_PCT": np.sum(f - y) / np.sum(y) * 100}
    if inf is not None and sup is not None:
        m["COBERTURA_95"] = np.mean((y >= np.asarray(inf, float)) & (y <= np.asarray(sup, float))) * 100
    return {k: float(v) for k, v in m.items()}


if __name__ == "__main__":
    # Autoprueba de las fórmulas: real (100, 200), pronóstico (110, 180).
    m = metricas_pronostico([100, 200], [110, 180], [90, 150], [95, 210])   # 100 queda fuera de [90, 95]
    assert m["MAE"] == 15 and abs(m["RMSE"] - np.sqrt(250)) < 1e-9
    assert abs(m["MAPE"] - 10) < 1e-9 and abs(m["WAPE"] - 10) < 1e-9
    assert abs(m["SESGO_PCT"] - (-10 / 3)) < 1e-9 and m["COBERTURA_95"] == 50
    assert _a_fecha_key(date(2026, 11, 23)) == 20261123
    assert _ESQUEMA_PROHIBIDO.search("select * from silver.ventas") and not _ESQUEMA_PROHIBIDO.search("from gold.x")
    assert all(_ESQUEMA_PROHIBIDO.search(q) for q in ("SELECT TOP (1) lote_id FROM [control].[lote_carga]",
                                                      'SELECT * FROM "bronze".iowa_ventas', "FROM DW_AMBAR.Silver .venta"))
    assert not _ESQUEMA_PROHIBIDO.search("SELECT control_id FROM gold.[silver_x]")
    print("ambar.py: autoprueba correcta")

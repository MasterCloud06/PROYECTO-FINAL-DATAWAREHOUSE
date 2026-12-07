"""
Descarga y extracción reproducible de las fuentes del proyecto ÁMBAR (INF432).

Fuentes (todas públicas):
  1. Iowa Liquor Sales, 2021..2026  (Iowa Department of Revenue, Iowa Data Hub, CC BY 4.0)  -> CSV
  2. Iowa Liquor Products            (Iowa Department of Revenue, Iowa Data Hub, CC BY 4.0)  -> JSON Lines
  3. Iowa Liquor Stores              (Iowa Department of Revenue, Iowa Data Hub, CC BY 4.0)  -> CSV con geometría WKT
  4. County Population Totals 2020-2025 (U.S. Census Bureau, dominio público)                -> CSV ancho, latin-1

Alcance de la extracción de ventas (la única fuente que se acota):
  - Período: 2021-01-01 .. 2026-11-30 (archivos anuales completos).
  - Región: tiendas del condado de Johnson, Iowa (FIPS 19103). Una tienda pertenece a la región
    si alguna de sus líneas declara county_fips_code = 19103. Se extraen TODAS las líneas de esas
    tiendas, incluidas las que vienen sin condado, para que la limpieza ocurra en Plata y no aquí.
  - Las filas extraídas se copian sin modificar ningún valor (mismas 23 columnas, mismo orden).

Uso:
    python data/descargar_fuentes.py               # reproduce el corte: descarga solo lo que falte y extrae
    python data/descargar_fuentes.py --solo-extraer
    python data/descargar_fuentes.py --actualizar  # corte NUEVO: vuelve a descargar todas las fuentes

Genera data/raw/manifiesto_fuentes.csv con filas, bytes y SHA-256 de cada archivo.
Todo se extrae primero en data/raw/_extraccion_nueva. Solo cuando el corte completo está escrito
y validado reemplaza de una vez a ventas/, productos/, tiendas/, censo/ y al manifiesto; si algo
falla, el corte anterior queda como estaba. Los catálogos llevan la fecha de su descarga
(adquisición), no la del día en que se extrae.
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import io
import shutil
import sys
import urllib.request
import zipfile
from datetime import date
from pathlib import Path

RAIZ = Path(__file__).resolve().parent
RAW = RAIZ / "raw"
DESCARGAS = RAW / "_descargas"          # excluido de git (archivos de cientos de MB)
NUEVO = RAW / "_extraccion_nueva"        # corte en preparación (excluido de git)
ANTERIOR = RAW / "_anterior"             # corte vigente apartado mientras se publica el nuevo
PUBLICADOS = ["ventas", "productos", "tiendas", "censo", "manifiesto_fuentes.csv"]

URL_HUB = "https://data.iowa.gov/api/dataset-download?path=datasets%2F{id}%2Frows.{fmt}"
URL_CENSO = ("https://www2.census.gov/programs-surveys/popest/datasets/2020-2025/"
             "counties/totals/co-est2025-alldata.csv")

VENTAS_POR_ANIO = {2021: 1258, 2022: 1259, 2023: 1260, 2024: 1261, 2025: 1262, 2026: 1263}
ID_PRODUCTOS, ID_TIENDAS = 1029, 1028
FIPS_REGION = {"19103"}                  # Johnson County, Iowa
FECHA_FIN = "2026-11-30"

csv.field_size_limit(10_000_000)


def descargar(url: str, destino: Path, actualizar: bool = False) -> None:
    if destino.exists() and destino.stat().st_size > 0 and not actualizar:
        return
    destino.parent.mkdir(parents=True, exist_ok=True)
    tmp = destino.with_suffix(destino.suffix + ".part")
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (INF432 academic project)"})
    print(f"  descargando {url}")
    with urllib.request.urlopen(req, timeout=600) as r, open(tmp, "wb") as f:
        shutil.copyfileobj(r, f, length=1 << 20)
    tmp.replace(destino)


def fecha_adquisicion(ruta: Path) -> str:
    # shortcut: es la hora de modificación del archivo descargado; copiar _descargas sin conservarla
    # cambia el nombre del catálogo. Si se necesitara una fecha auditable, guardarla al descargar.
    return date.fromtimestamp(ruta.stat().st_mtime).strftime("%Y%m%d")


def sha256(ruta: Path) -> str:
    h = hashlib.sha256()
    with open(ruta, "rb") as f:
        for bloque in iter(lambda: f.read(1 << 20), b""):
            h.update(bloque)
    return h.hexdigest()


def filas_csv(ruta: Path) -> int:
    # El archivo del Censo viene en latin-1 (p. ej. "Doña Ana County"); los demás en UTF-8.
    cod = "latin-1" if ruta.parent.name == "censo" else "utf-8"
    with open(ruta, encoding=cod, newline="") as f:
        return sum(1 for _ in csv.reader(f)) - 1


def monto_total(ruta: Path) -> str:
    """Suma exacta (Decimal) de sales_dollars: cifra de control FUENTE -> BRONCE."""
    from decimal import Decimal, InvalidOperation
    total = Decimal(0)
    with open(ruta, encoding="utf-8", newline="") as f:
        lector = csv.DictReader(f)
        for fila in lector:
            try:
                total += Decimal(fila["sales_dollars"])
            except (InvalidOperation, TypeError):
                pass   # valores no numéricos: los rechaza Plata
    return f"{total:.2f}"


COLUMNAS_VENTAS = [
    "invoice_id", "ordered_on", "store_no", "store_name", "store_address", "store_city", "store_zip_code",
    "county_fips_code", "county_name", "category_code", "category_name", "vendor_number", "vendor_name",
    "item_no", "im_desc", "pack", "bottle_volume_ml", "state_bottle_cost", "state_bottle_retail",
    "sales_bottles", "sales_dollars", "sales_liters", "sales_gallons"]


def leer_partes(zip_path: Path):
    """Itera (encabezado, fila) de todas las partes CSV de un zip anual, en orden de nombre."""
    with zipfile.ZipFile(zip_path) as z:
        for nombre in sorted(n for n in z.namelist() if n.endswith(".csv")):
            with z.open(nombre) as b:
                lector = csv.reader(io.TextIOWrapper(b, encoding="utf-8", newline=""))
                encabezado = next(lector)
                for fila in lector:
                    yield encabezado, fila


def leer_partes_json(zip_path: Path):
    """Misma salida que leer_partes, a partir de la exportación JSON Lines del portal.
    Los números se leen como texto (parse_float/parse_int=str) para no alterar su
    representación; null se convierte en cadena vacía, igual que en el CSV oficial."""
    import json
    with zipfile.ZipFile(zip_path) as z:
        for nombre in sorted(n for n in z.namelist() if n.endswith(".json")):
            with z.open(nombre) as b:
                for linea in io.TextIOWrapper(b, encoding="utf-8"):
                    if not linea.strip():
                        continue
                    d = json.loads(linea, parse_float=str, parse_int=str)
                    yield COLUMNAS_VENTAS, ["" if d.get(c) is None else str(d.get(c)) for c in COLUMNAS_VENTAS]


def leer_anio(ds: int):
    """CSV oficial del año; si el portal lo entrega vacío (pasó con 2025), su exportación JSON."""
    zcsv = DESCARGAS / f"ds_{ds}.zip"
    if zcsv.exists() and zipfile.is_zipfile(zcsv):
        return leer_partes(zcsv)
    return leer_partes_json(DESCARGAS / f"ds_{ds}_json.zip")


def tiendas_de_la_region() -> set[str]:
    tiendas: set[str] = set()
    for anio, ds in VENTAS_POR_ANIO.items():
        for enc, fila in leer_anio(ds):
            i_fips, i_store = enc.index("county_fips_code"), enc.index("store_no")
            if fila[i_fips] in FIPS_REGION:
                tiendas.add(fila[i_store])
    return tiendas


def extraer_ventas(tiendas: set[str], base: Path) -> list[Path]:
    salida = base / "ventas"
    salida.mkdir(parents=True, exist_ok=True)
    archivos = []
    for anio, ds in VENTAS_POR_ANIO.items():
        destino = salida / f"iowa_ventas_johnson_{anio}.csv"
        n = 0
        with open(destino, "w", encoding="utf-8", newline="") as f:
            escritor = csv.writer(f, lineterminator="\n")
            encabezado_escrito = False
            for enc, fila in leer_anio(ds):
                if not encabezado_escrito:
                    escritor.writerow(enc)
                    encabezado_escrito = True
                i_store, i_fecha = enc.index("store_no"), enc.index("ordered_on")
                if fila[i_store] in tiendas and fila[i_fecha][:10] <= FECHA_FIN:
                    escritor.writerow(fila)
                    n += 1
        print(f"  {destino.name}: {n:,} filas")
        archivos.append(destino)
    return archivos


def copiar_referencias(base: Path) -> list[Path]:
    pares = [
        (DESCARGAS / "ds_1029_json.zip", "productos/iowa_productos_{}.jsonl"),
        (DESCARGAS / "ds_1028.zip", "tiendas/iowa_tiendas_{}.csv"),
    ]
    out = []
    for zip_path, plantilla in pares:
        destino = base / plantilla.format(fecha_adquisicion(zip_path))
        destino.parent.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(zip_path) as z:
            nombre = z.namelist()[0]
            with z.open(nombre) as src, open(destino, "wb") as dst:
                shutil.copyfileobj(src, dst)
        out.append(destino)
    censo = base / "censo" / "co-est2025-alldata.csv"
    censo.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(DESCARGAS / "co-est2025-alldata.csv", censo)
    out.append(censo)
    return out


def escribir_manifiesto(archivos: list[Path], base: Path) -> None:
    hoy = date.today().isoformat()
    with open(base / "manifiesto_fuentes.csv", "w", encoding="utf-8", newline="") as f:
        w = csv.writer(f, lineterminator="\n")
        w.writerow(["archivo", "bytes", "filas", "sha256", "fecha_extraccion", "monto_total"])
        for a in archivos:
            if a.suffix == ".csv":
                filas = filas_csv(a)
            else:
                with open(a, encoding="utf-8") as g:
                    filas = sum(1 for _ in g)
            if filas <= 0:
                raise ValueError(f"{a.name} quedó sin filas: el corte no se publica")
            w.writerow([a.relative_to(base).as_posix(), a.stat().st_size, filas, sha256(a), hoy,
                        monto_total(a) if a.parent.name == "ventas" else ""])


def publicar() -> None:
    """Pone el corte de NUEVO en lugar del vigente. Si un movimiento falla (p. ej. un CSV abierto
    en Excel), deshace los anteriores: el corte vigente queda completo y coherente con su manifiesto."""
    ANTERIOR.mkdir()
    viejos, nuevos = [], []
    try:
        for p in PUBLICADOS:
            if (RAW / p).exists():
                (RAW / p).rename(ANTERIOR / p)
                viejos.append(p)
        for p in PUBLICADOS:
            (NUEVO / p).rename(RAW / p)
            nuevos.append(p)
    except BaseException:
        for p in reversed(nuevos):
            (RAW / p).rename(NUEVO / p)
        for p in reversed(viejos):
            (ANTERIOR / p).rename(RAW / p)
        ANTERIOR.rmdir()
        raise
    shutil.rmtree(ANTERIOR)
    NUEVO.rmdir()


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser()
    modo = ap.add_mutually_exclusive_group()
    modo.add_argument("--solo-extraer", action="store_true", help="no descarga: usa data/raw/_descargas")
    modo.add_argument("--actualizar", action="store_true", help="corte nuevo: vuelve a descargar todo")
    args = ap.parse_args(argv)

    if ANTERIOR.exists():
        print(f"ERROR: {ANTERIOR} quedó de una publicación interrumpida y guarda el corte anterior. "
              "Devuelva su contenido a data/raw (o bórrelo si ya no sirve) antes de extraer.", file=sys.stderr)
        return 1

    if not args.solo_extraer:
        print("1) Descargas" + (" (actualización: se reemplazan todas)" if args.actualizar else ""))
        # shortcut: si --actualizar se corta a mitad, _descargas mezcla archivos nuevos y viejos (cada uno
        # completo); repetir --actualizar antes de extraer.
        for anio, ds in VENTAS_POR_ANIO.items():
            zcsv = DESCARGAS / f"ds_{ds}.zip"
            descargar(URL_HUB.format(id=ds, fmt="csv"), zcsv, args.actualizar)
            if not zipfile.is_zipfile(zcsv):   # el portal respondió vacío: usar la exportación JSON
                descargar(URL_HUB.format(id=ds, fmt="json"), DESCARGAS / f"ds_{ds}_json.zip", args.actualizar)
        descargar(URL_HUB.format(id=ID_PRODUCTOS, fmt="json"), DESCARGAS / "ds_1029_json.zip", args.actualizar)
        descargar(URL_HUB.format(id=ID_TIENDAS, fmt="csv"), DESCARGAS / "ds_1028.zip", args.actualizar)
        descargar(URL_CENSO, DESCARGAS / "co-est2025-alldata.csv", args.actualizar)

    shutil.rmtree(NUEVO, ignore_errors=True)        # resto de una extracción interrumpida
    try:
        print("2) Tiendas de la región (FIPS 19103)")
        tiendas = tiendas_de_la_region()
        print(f"  {len(tiendas)} tiendas")

        print(f"3) Extracción sin modificar valores, en {NUEVO}")
        archivos = extraer_ventas(tiendas, NUEVO) + copiar_referencias(NUEVO)

        print("4) Manifiesto y validación")
        escribir_manifiesto(archivos, NUEVO)

        print("5) Publicación del corte completo")
        publicar()
    except BaseException:
        shutil.rmtree(NUEVO, ignore_errors=True)
        print(f"  publicación incompleta: el corte anterior está en {ANTERIOR}" if ANTERIOR.exists()
              else "  data/raw no se modificó: sigue el corte anterior", file=sys.stderr)
        raise
    print("  listo:", RAW / "manifiesto_fuentes.csv")
    return 0


if __name__ == "__main__":
    sys.exit(main())

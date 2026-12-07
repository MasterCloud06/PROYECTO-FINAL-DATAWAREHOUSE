"""
Autoprueba de data/descargar_fuentes.py (extracción y publicación del corte) y de la lectura
por manifiesto de data/perfilar_fuentes.py.

Usa DATOS SINTÉTICOS mínimos, creados en una carpeta temporal (dos años de ventas con cinco
líneas, un producto, dos tiendas y un condado): no lee ni modifica data/raw y no descarga nada.

Casos:
  1. Extracción normal: se publica el corte completo, solo con las líneas de las tiendas de la
     región (también la que viene sin condado), y los catálogos llevan la fecha de su descarga.
  2. Interrupción a mitad de un CSV de ventas: el corte anterior queda idéntico byte a byte.
  3. (Solo Windows) un archivo del corte vigente abierto impide publicar: se deshacen los
     movimientos y el corte anterior queda idéntico.
  4. Catálogos descargados otro día: queda un solo archivo por fuente y el perfilador sigue al
     manifiesto aunque alguien deje otro archivo en la carpeta.

Uso: python data/probar_descargar_fuentes.py
"""
from __future__ import annotations

import csv
import hashlib
import io
import os
import sys
import tempfile
import zipfile
from datetime import datetime
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import descargar_fuentes as dfu  # noqa: E402
import perfilar_fuentes as pf  # noqa: E402


def huellas(raw: Path) -> dict[str, str]:
    """SHA-256 de cada archivo de data/raw salvo las descargas."""
    return {p.relative_to(raw).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in sorted(raw.rglob("*")) if p.is_file() and "_descargas" not in p.parts}


def fijar_fecha(ruta: Path, fecha: str) -> None:
    t = datetime.strptime(fecha, "%Y-%m-%d").timestamp()
    os.utime(ruta, (t, t))


def zip_con(ruta: Path, nombre: str, texto: str) -> None:
    with zipfile.ZipFile(ruta, "w") as z:
        z.writestr(nombre, texto)
    fijar_fecha(ruta, "2026-01-15")


def ventas_csv(*lineas: tuple[str, str, str, str]) -> str:
    buf = io.StringIO()
    w = csv.writer(buf, lineterminator="\n")
    w.writerow(dfu.COLUMNAS_VENTAS)
    for fecha, tienda, fips, monto in lineas:
        v = dict.fromkeys(dfu.COLUMNAS_VENTAS, "")
        v.update(invoice_id=f"INV-{tienda}{fecha[5:7]}", ordered_on=fecha, store_no=tienda,
                 county_fips_code=fips, item_no="100", sales_dollars=monto)
        w.writerow([v[c] for c in dfu.COLUMNAS_VENTAS])
    return buf.getvalue()


def debe_fallar(excepcion: type[BaseException]) -> None:
    try:
        dfu.main(["--solo-extraer"])
    except excepcion:
        return
    raise AssertionError("la extracción debía fallar")


def main() -> int:
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
        raw = Path(tmp) / "raw"
        dfu.RAW, dfu.DESCARGAS = raw, raw / "_descargas"
        dfu.NUEVO, dfu.ANTERIOR = raw / "_extraccion_nueva", raw / "_anterior"
        dfu.VENTAS_POR_ANIO = {2021: 1258, 2022: 1259}
        pf.RAW = raw
        d = dfu.DESCARGAS
        d.mkdir(parents=True)
        # Tienda 10: de la región (FIPS 19103), con una línea sin condado. Tienda 20: otro condado.
        zip_con(d / "ds_1258.zip", "rows.csv", ventas_csv(
            ("2021-03-01", "10", "19103", "10.50"), ("2021-03-02", "10", "", "4.25"),
            ("2021-03-02", "20", "19113", "99.00")))
        zip_con(d / "ds_1259.zip", "rows.csv", ventas_csv(
            ("2022-05-10", "10", "19103", "7.00"), ("2022-05-11", "20", "19113", "1.00")))
        zip_con(d / "ds_1029_json.zip", "rows.json", '{"item_no": "100", "im_desc": "SINTETICO"}\n')
        zip_con(d / "ds_1028.zip", "rows.csv", "store,name\n10,TIENDA A\n20,TIENDA B\n")
        (d / "co-est2025-alldata.csv").write_text("SUMLEV,STATE,COUNTY,CTYNAME\n050,19,103,Johnson County\n",
                                                  encoding="latin-1")

        # 1. Extracción normal
        assert dfu.main(["--solo-extraer"]) == 0
        publicados = huellas(raw)
        assert sorted(publicados) == [
            "censo/co-est2025-alldata.csv", "manifiesto_fuentes.csv",
            "productos/iowa_productos_20260115.jsonl", "tiendas/iowa_tiendas_20260115.csv",
            "ventas/iowa_ventas_johnson_2021.csv", "ventas/iowa_ventas_johnson_2022.csv"], sorted(publicados)
        assert not dfu.NUEVO.exists() and not dfu.ANTERIOR.exists()
        with open(raw / "ventas/iowa_ventas_johnson_2021.csv", encoding="utf-8", newline="") as f:
            assert [fila[2] for fila in list(csv.reader(f))[1:]] == ["10", "10"]
        with open(raw / "manifiesto_fuentes.csv", encoding="utf-8", newline="") as f:
            man = {fila["archivo"]: fila for fila in csv.DictReader(f)}
        assert {a: fila["sha256"] for a, fila in man.items()} == \
               {a: h for a, h in publicados.items() if a != "manifiesto_fuentes.csv"}
        assert (man["ventas/iowa_ventas_johnson_2021.csv"]["filas"],
                man["ventas/iowa_ventas_johnson_2021.csv"]["monto_total"]) == ("2", "14.75")
        print("1. extracción normal: corte publicado y coherente con su manifiesto")

        # 2. Interrupción a mitad del primer CSV de ventas
        original, llamadas = dfu.leer_anio, []

        def leer_con_falla(ds: int):
            llamadas.append(ds)
            filas = original(ds)
            if len(llamadas) <= len(dfu.VENTAS_POR_ANIO):     # lectura de tiendas_de_la_region
                return filas

            def cortado():
                yield next(filas)
                raise OSError("interrupción simulada a mitad del CSV")
            return cortado()

        dfu.leer_anio = leer_con_falla
        try:
            debe_fallar(OSError)
        finally:
            dfu.leer_anio = original
        assert huellas(raw) == publicados and not dfu.NUEVO.exists() and not dfu.ANTERIOR.exists()
        print("2. interrupción: el corte anterior quedó idéntico")

        # 3. Un archivo del corte vigente abierto durante la publicación
        if os.name == "nt":
            with open(raw / "tiendas/iowa_tiendas_20260115.csv", "rb"):
                debe_fallar(PermissionError)
            assert huellas(raw) == publicados and not dfu.NUEVO.exists() and not dfu.ANTERIOR.exists()
            print("3. archivo abierto: se deshizo la publicación y el corte anterior quedó idéntico")
        else:
            print("3. omitido: el bloqueo por archivo abierto solo ocurre en Windows")

        # 4. Catálogos descargados otro día
        for z in ("ds_1029_json.zip", "ds_1028.zip"):
            fijar_fecha(d / z, "2026-03-01")
        assert dfu.main(["--solo-extraer"]) == 0
        assert [p.name for p in (raw / "productos").iterdir()] == ["iowa_productos_20260301.jsonl"]
        assert [p.name for p in (raw / "tiendas").iterdir()] == ["iowa_tiendas_20260301.csv"]
        (raw / "productos/iowa_productos_20200101.jsonl").write_text("{}\n", encoding="utf-8")
        assert pf.del_manifiesto("productos") == [raw / "productos/iowa_productos_20260301.jsonl"]
        assert [p.name for p in pf.del_manifiesto("ventas")] == ["iowa_ventas_johnson_2021.csv",
                                                                 "iowa_ventas_johnson_2022.csv"]
        print("4. catálogo nuevo: un archivo por fuente y el perfilador sigue al manifiesto")
    print("AUTOPRUEBA CORRECTA (datos sintéticos; data/raw no se tocó)")
    return 0


if __name__ == "__main__":
    sys.exit(main())

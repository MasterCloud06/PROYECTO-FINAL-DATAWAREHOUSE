"""
Perfilado reproducible de las cuatro fuentes de ÁMBAR (antes de cargarlas al DW).

Salida: data/processed/perfilado_fuentes.json y data/processed/perfilado_fuentes.md
Uso:    python data/perfilar_fuentes.py

El perfilado solo LEE los archivos que lista data/raw/manifiesto_fuentes.csv (el corte vigente,
no lo que haya en cada carpeta) y no los modifica. Sus hallazgos justifican las reglas de
calidad de la capa Plata (ver control.regla_calidad).
"""
from __future__ import annotations

import json
import re
from pathlib import Path

import numpy as np
import pandas as pd

RAW = Path(__file__).resolve().parent / "raw"
OUT = Path(__file__).resolve().parent / "processed"
OUT.mkdir(exist_ok=True)


def del_manifiesto(fuente: str) -> list[Path]:
    m = pd.read_csv(RAW / "manifiesto_fuentes.csv", dtype=str)
    return [RAW / a for a in sorted(m.archivo) if a.startswith(f"{fuente}/")]


def vacios(df: pd.DataFrame) -> dict:
    return {c: int((df[c].isna() | (df[c].astype(str).str.strip() == "")).sum()) for c in df.columns}


def perfil_ventas() -> dict:
    archivos = del_manifiesto("ventas")
    df = pd.concat([pd.read_csv(a, dtype=str, keep_default_na=False).assign(_archivo=a.name) for a in archivos],
                   ignore_index=True)
    r: dict = {"filas": len(df), "columnas": df.shape[1] - 1, "archivos": [a.name for a in archivos]}
    r["vacios"] = {k: v for k, v in vacios(df.drop(columns="_archivo")).items() if v}
    r["fecha_min"], r["fecha_max"] = df.ordered_on.min(), df.ordered_on.max()
    r["fechas_formato_iso"] = int(df.ordered_on.str.fullmatch(r"\d{4}-\d{2}-\d{2}").sum())

    viejo = df.invoice_id.str.fullmatch(r"INV-\d{11}")
    nuevo = df.invoice_id.str.fullmatch(r"INV-\d{1,7}")
    r["invoice_formato_antiguo"] = int(viejo.sum())
    r["invoice_formato_nuevo"] = int(nuevo.sum())
    r["invoice_otro_formato"] = int((~viejo & ~nuevo).sum())
    r["fecha_inicio_formato_nuevo"] = df.loc[nuevo, "ordered_on"].min() if nuevo.any() else None
    r["fecha_fin_formato_antiguo"] = df.loc[viejo, "ordered_on"].max() if viejo.any() else None
    r["invoice_id_repetido_formato_antiguo"] = int(df.loc[viejo, "invoice_id"].duplicated().sum())
    r["invoice_id_repetido_formato_nuevo"] = int(df.loc[nuevo, "invoice_id"].duplicated().sum())
    cols = [c for c in df.columns if c != "_archivo"]
    r["duplicados_exactos"] = int(df.duplicated(subset=cols).sum())
    clave_nueva = df.loc[nuevo, ["invoice_id", "item_no"]]
    r["nuevo_formato_invoice_item_repetido"] = int(clave_nueva.duplicated().sum())
    sin_exactos = df.loc[nuevo].drop_duplicates(subset=cols)
    r["nuevo_formato_invoice_item_repetido_sin_exactos"] = int(sin_exactos[["invoice_id", "item_no"]].duplicated().sum())

    num = lambda c: pd.to_numeric(df[c], errors="coerce")
    b, d, l, v = num("sales_bottles"), num("sales_dollars"), num("sales_liters"), num("bottle_volume_ml")
    ret, cost = num("state_bottle_retail"), num("state_bottle_cost")
    r["botellas_no_numericas"] = int(b.isna().sum())
    r["botellas_negativas"] = int((b < 0).sum())
    r["botellas_cero"] = int((b == 0).sum())
    r["dolares_negativos"] = int((d < 0).sum())
    r["dolares_cero"] = int((d == 0).sum())
    r["monto_negativo_total"] = float(d[d < 0].sum())
    r["volumen_ml_fuera_rango"] = int(((v <= 0) | (v > 10000)).sum())
    r["volumen_ml_valores"] = sorted(map(float, v.dropna().unique()))[:40]
    litros_calc = b * v / 1000
    r["litros_inconsistentes_>0.01"] = int(((l - litros_calc).abs() > 0.01).sum())
    r["litros_inconsistentes_por_anio"] = (((l - litros_calc).abs() > 0.01)
                                           .groupby(df.ordered_on.str[:4]).sum().astype(int).to_dict())
    r["retail_disponible"] = int(ret.notna().sum())
    r["retail_desde"] = df.loc[ret.notna(), "ordered_on"].min() if ret.notna().any() else None
    r["dolares_vs_botellas_x_precio_>0.01"] = int(((d - b * ret).abs() > 0.011).sum())
    r["costo_mayor_que_precio"] = int((cost > ret).sum())

    # Variantes de texto por clave de negocio (evidencia para SCD2 y estandarización)
    r["tiendas_distintas"] = int(df.store_no.nunique())
    r["tiendas_con_mas_de_un_nombre"] = int((df.groupby("store_no").store_name.nunique() > 1).sum())
    r["tiendas_con_mas_de_una_direccion"] = int((df.groupby("store_no").store_address.nunique() > 1).sum())
    r["ciudades_variantes"] = sorted(df.store_city.unique().tolist())
    r["zip_variantes"] = sorted(df.store_zip_code.unique().tolist())
    r["condados_variantes"] = sorted(df.county_name.unique().tolist())
    r["productos_distintos"] = int(df.item_no.nunique())
    r["productos_con_mas_de_una_descripcion"] = int((df.groupby("item_no").im_desc.nunique() > 1).sum())
    r["productos_con_mas_de_una_categoria"] = int((df.groupby("item_no").category_code.nunique() > 1).sum())
    r["productos_con_mas_de_un_proveedor"] = int((df.groupby("item_no").vendor_number.nunique() > 1).sum())
    r["categorias_codigo"] = int(df.category_code.nunique())
    r["categorias_codigo_con_mas_de_un_nombre"] = (
        df.groupby("category_code").category_name.unique().loc[lambda s: s.map(len) > 1]
        .map(list).to_dict())
    r["proveedores_distintos_texto"] = int(df.vendor_number.nunique())
    r["proveedores_distintos_numerico"] = int(pd.to_numeric(df.vendor_number, errors="coerce").nunique())
    vn = df.assign(vnum=pd.to_numeric(df.vendor_number, errors="coerce"))
    multi = vn.groupby("vnum").vendor_name.unique().loc[lambda s: s.map(len) > 1]
    r["proveedores_con_mas_de_un_nombre"] = int(len(multi))
    r["proveedores_nombres_ejemplo"] = {str(int(k)): list(v)[:4] for k, v in list(multi.items())[:12]}
    r["nombres_con_espacios_dobles"] = int(df.vendor_name.str.contains("  ").sum() + df.store_address.str.contains("  ").sum())
    r["store_no_con_cero_izquierda"] = int(df.store_no.str.match(r"0\d").sum())
    r["filas_por_anio"] = df.ordered_on.str[:4].value_counts().sort_index().to_dict()
    r["ordenes_en_fin_de_semana"] = int(pd.to_datetime(df.ordered_on).dt.dayofweek.ge(5).sum())

    # Duplicados exactos: ¿son días completos publicados dos veces?
    dup = df.duplicated(subset=cols)
    por_dia = dup.groupby(df.ordered_on).mean()
    r["dias_con_duplicados"] = int((por_dia > 0).sum())
    r["dias_con_todas_sus_lineas_duplicadas"] = int((por_dia.round(9) == 0.5).sum())
    r["duplicados_por_mes"] = {k: int(v) for k, v in dup.groupby(df.ordered_on.str[:7]).sum().items() if v}
    r["monto_duplicados_exactos"] = round(float(d[dup].sum()), 2)

    # Claves de línea después de quitar los duplicados exactos
    u = df.loc[~dup]
    antiguo = u.invoice_id.str.fullmatch(r"R?INV-\d{11}")
    r["filas_tras_quitar_duplicados"] = len(u)
    r["devoluciones_rinv"] = int(u.invoice_id.str.startswith("RINV-").sum())
    r["devoluciones_rinv_todas_negativas"] = bool((num("sales_bottles")[~dup][u.invoice_id.str.startswith("RINV-")] < 0).all())
    r["formato_antiguo_invoice_repetido_tras_dedup"] = int(u.loc[antiguo, "invoice_id"].duplicated().sum())
    fac = u.loc[antiguo].assign(fac=u.invoice_id.str[:-5]).groupby("fac").agg(t=("store_no", "nunique"), f=("ordered_on", "nunique"))
    r["formato_antiguo_factura_(sin_5_ultimos)_con_varias_tiendas_o_fechas"] = int(((fac.t > 1) | (fac.f > 1)).sum())
    nu = u.loc[~antiguo]
    r["formato_nuevo_invoice_item_colisiones_filas"] = int(nu.duplicated(subset=["invoice_id", "item_no"], keep=False).sum())
    g = nu.groupby("invoice_id").agg(t=("store_no", "nunique"), f=("ordered_on", "nunique"))
    r["formato_nuevo_factura_con_varias_tiendas_o_fechas"] = int(((g.t > 1) | (g.f > 1)).sum())
    lu = (num("sales_liters") - b * v / 1000).abs()[~dup] > 0.01
    r["litros_inconsistentes_tras_dedup"] = int(lu.sum())
    r["litros_inconsistentes_ejemplo"] = u.loc[lu, ["ordered_on", "sales_bottles", "bottle_volume_ml", "sales_liters"]].head(3).to_dict("records")
    return r, df


def perfil_productos() -> dict:
    archivo, = del_manifiesto("productos")   # exactamente uno
    lineas = archivo.read_text(encoding="utf-8").splitlines()
    docs, invalidas = [], 0
    for ln in lineas:
        try:
            docs.append(json.loads(ln, parse_float=str, parse_int=str))
        except json.JSONDecodeError:
            invalidas += 1
    p = pd.DataFrame(docs).astype(str).replace({"None": ""})
    r = {"filas": len(lineas), "json_invalidos": invalidas, "columnas": list(p.columns)}
    r["vacios"] = {k: v for k, v in vacios(p).items() if v}
    r["item_no_duplicados"] = int(p.item_no.duplicated().sum())
    r["items_con_varias_categorias"] = int((p.groupby("item_no").category_name.nunique() > 1).sum())
    r["duplicados_exactos"] = int(p.duplicated().sum())
    r["report_as_of"] = sorted(p.report_as_of.unique().tolist())
    r["vendor_name_espacios_dobles"] = int(p.vendor_name.str.contains("  ").sum())
    r["categorias"] = int(p.category_name.nunique())
    r["list_on_no_fecha"] = int((~p.list_on.str.fullmatch(r"\d{4}-\d{2}-\d{2}")).sum())
    proof = pd.to_numeric(p.proof, errors="coerce")
    r["proof_fuera_rango_0_200"] = int(((proof < 0) | (proof > 200)).sum())
    r["upc_vacios"] = int((p.upc == "").sum())
    return r, p


def perfil_tiendas() -> dict:
    archivo, = del_manifiesto("tiendas")
    t = pd.read_csv(archivo, dtype=str, keep_default_na=False)
    r = {"filas": len(t), "columnas": list(t.columns), "vacios": {k: v for k, v in vacios(t).items() if v}}
    r["store_con_cero_izquierda"] = int(t.store.str.match(r"0\d").sum())
    r["store_duplicados_texto"] = int(t.store.duplicated().sum())
    r["store_duplicados_numericos"] = int(pd.to_numeric(t.store, errors="coerce").duplicated().sum())
    r["estados"] = t.store_status.value_counts().to_dict()
    r["point_validos"] = int(t.store_address.str.fullmatch(r"POINT\(-?\d+(\.\d+)? -?\d+(\.\d+)?\)").sum())
    r["zip_no_5_digitos"] = int((~t.zip_code.str.fullmatch(r"\d{5}")).sum())
    return r, t


def perfil_censo() -> dict:
    archivo, = del_manifiesto("censo")
    c = pd.read_csv(archivo, dtype=str, encoding="latin-1", keep_default_na=False)
    ia = c[c.STATE == "19"]
    r = {"filas": len(c), "columnas": c.shape[1], "filas_iowa": len(ia),
         "iowa_condados": int((ia.SUMLEV == "050").sum()), "iowa_estado": int((ia.SUMLEV == "040").sum()),
         "anios_poblacion": [x for x in c.columns if x.startswith("POPESTIMATE")],
         "nombres_con_sufijo_County": int(ia.CTYNAME.str.endswith(" County").sum()),
         "caracteres_no_ascii_en_nombres": int(c.CTYNAME.map(lambda s: any(ord(ch) > 127 for ch in s)).sum())}
    return r, ia


def main() -> None:
    rv, ventas = perfil_ventas()
    rp, prod = perfil_productos()
    rt, tiendas = perfil_tiendas()
    rc, censo = perfil_censo()

    # Cruces entre fuentes
    st_v = set(pd.to_numeric(ventas.store_no, errors="coerce").dropna().astype(int))
    st_t = set(pd.to_numeric(tiendas.store, errors="coerce").dropna().astype(int))
    it_v, it_p = set(ventas.item_no), set(prod.item_no)
    fips_v = set(ventas.county_fips_code) - {""}
    fips_c = set(censo.STATE + censo.COUNTY)
    cruces = {
        "tiendas_ventas_en_registro": len(st_v & st_t), "tiendas_ventas_sin_registro": sorted(st_v - st_t),
        "tiendas_coinciden_solo_sin_ceros": len({int(s) for s in tiendas.store if s.startswith("0")} & st_v),
        "productos_ventas_en_catalogo": len(it_v & it_p), "productos_ventas_sin_catalogo": len(it_v - it_p),
        "condados_ventas_en_censo": len(fips_v & fips_c), "condados_ventas": sorted(fips_v),
    }
    reporte = {"ventas": rv, "productos": rp, "tiendas": rt, "censo": rc, "cruces": cruces}
    (OUT / "perfilado_fuentes.json").write_text(json.dumps(reporte, indent=2, ensure_ascii=False, default=str),
                                                encoding="utf-8")
    with open(OUT / "perfilado_fuentes.md", "w", encoding="utf-8") as f:
        f.write("# Perfilado de fuentes · ÁMBAR\n\n")
        for k, v in reporte.items():
            f.write(f"## {k}\n\n```json\n{json.dumps(v, indent=2, ensure_ascii=False, default=str)}\n```\n\n")
    print(json.dumps(reporte, indent=1, ensure_ascii=False, default=str)[:20000])


if __name__ == "__main__":
    main()

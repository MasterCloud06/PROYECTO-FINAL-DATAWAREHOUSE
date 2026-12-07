# Perfilado de fuentes · ÁMBAR

## ventas

```json
{
  "filas": 769462,
  "columnas": 23,
  "archivos": [
    "iowa_ventas_johnson_2021.csv",
    "iowa_ventas_johnson_2022.csv",
    "iowa_ventas_johnson_2023.csv",
    "iowa_ventas_johnson_2024.csv",
    "iowa_ventas_johnson_2025.csv",
    "iowa_ventas_johnson_2026.csv"
  ],
  "vacios": {
    "store_address": 933,
    "store_city": 933,
    "store_zip_code": 933,
    "county_fips_code": 933,
    "county_name": 933,
    "vendor_number": 1,
    "vendor_name": 1,
    "state_bottle_cost": 579234,
    "state_bottle_retail": 579234
  },
  "fecha_min": "2021-01-04",
  "fecha_max": "2026-11-30",
  "fechas_formato_iso": 769462,
  "invoice_formato_antiguo": 596990,
  "invoice_formato_nuevo": 171956,
  "invoice_otro_formato": 516,
  "fecha_inicio_formato_nuevo": "2025-09-02",
  "fecha_fin_formato_antiguo": "2025-08-29",
  "invoice_id_repetido_formato_antiguo": 46260,
  "invoice_id_repetido_formato_nuevo": 164200,
  "duplicados_exactos": 70947,
  "nuevo_formato_invoice_item_repetido": 24759,
  "nuevo_formato_invoice_item_repetido_sin_exactos": 114,
  "botellas_no_numericas": 0,
  "botellas_negativas": 516,
  "botellas_cero": 0,
  "dolares_negativos": 516,
  "dolares_cero": 0,
  "monto_negativo_total": -98700.8,
  "volumen_ml_fuera_rango": 0,
  "volumen_ml_valores": [
    20.0,
    25.0,
    50.0,
    100.0,
    175.0,
    200.0,
    375.0,
    400.0,
    600.0,
    603.0,
    700.0,
    750.0,
    800.0,
    850.0,
    900.0,
    950.0,
    1000.0,
    1100.0,
    1125.0,
    1200.0,
    1750.0,
    1800.0,
    2250.0,
    2400.0,
    3000.0,
    3500.0,
    3750.0,
    4500.0,
    5250.0
  ],
  "litros_inconsistentes_>0.01": 31289,
  "litros_inconsistentes_por_anio": {
    "2021": 0,
    "2022": 0,
    "2023": 0,
    "2024": 0,
    "2025": 25914,
    "2026": 5375
  },
  "retail_disponible": 190228,
  "retail_desde": "2025-07-01",
  "dolares_vs_botellas_x_precio_>0.01": 36210,
  "costo_mayor_que_precio": 0,
  "tiendas_distintas": 111,
  "tiendas_con_mas_de_un_nombre": 17,
  "tiendas_con_mas_de_una_direccion": 11,
  "ciudades_variantes": [
    "",
    "CORALVILLE",
    "HILLS",
    "IOWA CITY",
    "LONE TREE",
    "LONETREE",
    "NORTH LIBERTY",
    "OXFORD",
    "SHUEYVILLE",
    "SOLON",
    "SWISHER",
    "TIFFIN"
  ],
  "zip_variantes": [
    "",
    "52235",
    "52240",
    "52241",
    "52245",
    "52246",
    "52317",
    "52322",
    "52327",
    "52333",
    "52338",
    "52340",
    "52755"
  ],
  "condados_variantes": [
    "",
    "JOHNSON"
  ],
  "productos_distintos": 7500,
  "productos_con_mas_de_una_descripcion": 557,
  "productos_con_mas_de_una_categoria": 763,
  "productos_con_mas_de_un_proveedor": 530,
  "categorias_codigo": 57,
  "categorias_codigo_con_mas_de_un_nombre": {
    "1081300": [
      "AMERICAN CORDIALS & LIQUEURS",
      "AMERICAN CORDIALS & LIQUEUR"
    ],
    "1082100": [
      "IMPORTED CORDIALS & LIQUEURS",
      "IMPORTED CORDIALS & LIQUEUR"
    ],
    "1091100": [
      "AMERICAN DISTILLED SPIRITS SPECIALTY",
      "AMERICAN DISTILLED SPIRIT SPECIALTY"
    ],
    "1092100": [
      "IMPORTED DISTILLED SPIRITS SPECIALTY",
      "IMPORTED DISTILLED SPIRIT SPECIALTY"
    ]
  },
  "proveedores_distintos_texto": 298,
  "proveedores_distintos_numerico": 297,
  "proveedores_con_mas_de_un_nombre": 10,
  "proveedores_nombres_ejemplo": {
    "79": [
      "BRECKENRIDGE DISTILLERY",
      "BRECKENRIDGE DISTILLERY / DOUBLE DIAMOND DISTILLERY LLC"
    ],
    "239": [
      "RUSSIAN STANDARD VODKA",
      "GREEN MARK USA & ZUBROWKA USA / RUSSIAN STANDARD"
    ],
    "306": [
      "MISSISSIPPI RIVER DISTIL",
      "MISSISSIPPI RIVER DISTILLING COMPANY LLC"
    ],
    "322": [
      "PRESTIGE WINE & SPIRITS GROUP",
      "PRESTIGE WINE & SPIRITS GROUP / UNITED STATES DISTILLED PRODUCTS CO",
      "USDP / UNITED STATES DISTILLED PRODUCTS CO"
    ],
    "338": [
      "NICHE IMPORT CO",
      "MARUSSIA BEVERAGES USA, INC / NICHE IMPORT"
    ],
    "479": [
      "VIN DIVINO LTD",
      "VIN DIVINO LTD / GONZALEZ BYASS USA"
    ],
    "521": [
      "JEM BEVERAGE COMPANY",
      "JEM BEVERAGE COMPANY / WESTERN SON"
    ],
    "620": [
      "MPL BRANDS NV INC",
      "MPL BRANDS NV INC/ PATCO BRANDS"
    ],
    "785": [
      "MAISON FERRAND USA",
      "MAISON FERRAND USA / COGNAC FERRAND USA INC"
    ],
    "895": [
      "BLUE MERANTI, LLC",
      "BLUE MERANTI, LLC/HELMSMAN IMPORTS"
    ]
  },
  "nombres_con_espacios_dobles": 219039,
  "store_no_con_cero_izquierda": 62936,
  "filas_por_anio": {
    "2021": 148030,
    "2022": 143112,
    "2023": 120585,
    "2024": 114669,
    "2025": 135204,
    "2026": 107862
  },
  "ordenes_en_fin_de_semana": 853,
  "dias_con_duplicados": 127,
  "dias_con_todas_sus_lineas_duplicadas": 126,
  "duplicados_por_mes": {
    "2021-10": 2336,
    "2021-11": 11274,
    "2021-12": 11254,
    "2022-11": 10945,
    "2022-12": 10479,
    "2025-09": 1,
    "2025-10": 4298,
    "2025-11": 9047,
    "2025-12": 11313
  },
  "monto_duplicados_exactos": 15056569.93,
  "filas_tras_quitar_duplicados": 698515,
  "devoluciones_rinv": 474,
  "devoluciones_rinv_todas_negativas": true,
  "formato_antiguo_invoice_repetido_tras_dedup": 0,
  "formato_antiguo_factura_(sin_5_ultimos)_con_varias_tiendas_o_fechas": 0,
  "formato_nuevo_invoice_item_colisiones_filas": 228,
  "formato_nuevo_factura_con_varias_tiendas_o_fechas": 0,
  "litros_inconsistentes_tras_dedup": 18332,
  "litros_inconsistentes_ejemplo": [
    {
      "ordered_on": "2025-11-03",
      "sales_bottles": "1",
      "bottle_volume_ml": "50",
      "sales_liters": "0"
    },
    {
      "ordered_on": "2025-11-03",
      "sales_bottles": "6",
      "bottle_volume_ml": "750",
      "sales_liters": "4"
    },
    {
      "ordered_on": "2025-11-03",
      "sales_bottles": "1",
      "bottle_volume_ml": "50",
      "sales_liters": "0"
    }
  ]
}
```

## productos

```json
{
  "filas": 14124,
  "json_invalidos": 0,
  "columnas": [
    "item_no",
    "category_name",
    "im_desc",
    "vendor_no",
    "vendor_name",
    "bottle_volume_ml",
    "pack",
    "inner_pack",
    "age",
    "proof",
    "list_on",
    "upc",
    "scc",
    "state_bottle_cost",
    "state_case_cost",
    "state_bottle_retail",
    "report_as_of"
  ],
  "vacios": {
    "scc": 3560
  },
  "item_no_duplicados": 2390,
  "items_con_varias_categorias": 2372,
  "duplicados_exactos": 0,
  "report_as_of": [
    "2026-12-01"
  ],
  "vendor_name_espacios_dobles": 1580,
  "categorias": 48,
  "list_on_no_fecha": 0,
  "proof_fuera_rango_0_200": 0,
  "upc_vacios": 0
}
```

## tiendas

```json
{
  "filas": 3122,
  "columnas": [
    "store",
    "name",
    "store_status",
    "address",
    "city",
    "state",
    "zip_code",
    "store_address",
    "report_date"
  ],
  "vacios": {
    "store_address": 1
  },
  "store_con_cero_izquierda": 891,
  "store_duplicados_texto": 0,
  "store_duplicados_numericos": 0,
  "estados": {
    "A": 2172,
    "I": 950
  },
  "point_validos": 3121,
  "zip_no_5_digitos": 0
}
```

## censo

```json
{
  "filas": 3195,
  "columnas": 99,
  "filas_iowa": 100,
  "iowa_condados": 99,
  "iowa_estado": 1,
  "anios_poblacion": [
    "POPESTIMATE2020",
    "POPESTIMATE2021",
    "POPESTIMATE2022",
    "POPESTIMATE2023",
    "POPESTIMATE2024",
    "POPESTIMATE2025"
  ],
  "nombres_con_sufijo_County": 99,
  "caracteres_no_ascii_en_nombres": 1
}
```

## cruces

```json
{
  "tiendas_ventas_en_registro": 111,
  "tiendas_ventas_sin_registro": [],
  "tiendas_coinciden_solo_sin_ceros": 29,
  "productos_ventas_en_catalogo": 7494,
  "productos_ventas_sin_catalogo": 6,
  "condados_ventas_en_censo": 1,
  "condados_ventas": [
    "19103"
  ]
}
```


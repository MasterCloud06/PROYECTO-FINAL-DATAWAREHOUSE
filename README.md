# INF432_PF_Bruno_Cortez_Villarroel · ÁMBAR: sistema de soporte a la decisión para la distribución mayorista de licores

Proyecto final de **INF432 · Sistemas para el Soporte a la Toma de Decisiones**, Universidad Autónoma «Gabriel René Moreno», Facultad de Ingeniería en Ciencias de la Computación y Telecomunicaciones.

| | |
|---|---|
| Grupo | Sin número asignado: el repositorio y los archivos llevan los apellidos de los integrantes (`Bruno_Cortez_Villarroel`) |
| Integrantes | Jesus Anthony Bruno Stroebel (registro 220000581)<br>Miguel Angel Cortez Aldana (registro 220001057)<br>Fernando Kenji Villarroel Henzan (registro 220030464) |
| Docente | Oscar Abuawad |
| Rubro | Comercio: distribución mayorista de bebidas espirituosas |
| Organización (escenario sobre datos públicos) | Oficina regional de la distribuidora estatal de licores de Iowa (EE. UU.) que abastece a las 111 tiendas con licencia del condado de Johnson |

## Qué decide ÁMBAR

| Código | Decisión | Decisor · frecuencia | KPI | Técnica | Power BI |
|---|---|---|---|---|---|
| D1 | Litros a preparar y despachar cada semana | Jefe de logística · semanal | WAPE del pronóstico | Prophet vs ARIMA vs ingenuo estacional | Pág. 4 |
| D2 | Nivel de servicio por tienda (visitas, entregas, surtido) | Gerente comercial · trimestral | Participación de venta del segmento | k-means | Págs. 3 y 5 |
| D3 | Familias y productos a priorizar en surtido y compras | Jefe de categorías · mensual | Crecimiento interanual, concentración de Pareto | Consultas OLAP | Págs. 1 y 2 |
| D4 | Tiendas a visitar primero por riesgo de caída de compras | Gerente comercial · mensual | Tasa de caída, sensibilidad del modelo | Árbol de decisión | Pág. 5 |

## Fuentes de datos (públicas)

| Fuente | Publicador · licencia | Formato | Filas | Período |
|---|---|---|---:|---|
| Iowa Liquor Sales (ids 1258-1263), tiendas del condado de Johnson | Iowa Department of Revenue, Iowa Data Hub · CC BY 4.0 | CSV | 769 462 | 2021-01-01 a 2026-11-30 |
| Iowa Liquor Products (id 1029) | Iowa Department of Revenue, Iowa Data Hub · CC BY 4.0 | JSON Lines | 14 124 | vigente al 2026-12-06 |
| Iowa Liquor Stores (id 1028) | Iowa Department of Revenue, Iowa Data Hub · CC BY 4.0 | CSV con geometría WKT | 3 122 | vigente al 2026-12-06 |
| County Population Totals 2020-2025 (CO-EST2025-ALLDATA) | U.S. Census Bureau · dominio público | CSV (latin-1) | 3 195 | 2020-2025 |

Los archivos están en `data/raw/` con su SHA-256 en `data/raw/manifiesto_fuentes.csv`. Son el corte del 2026-12-06 que usan el informe y la reconstrucción: no hace falta descargar nada. `python data/descargar_fuentes.py` descarga del portal oficial lo que falte en `data/raw/_descargas` (hoy, todo) y extrae el condado sin modificar ningún valor; con `--actualizar` vuelve a descargar todas las fuentes. Si el portal cambió, el resultado es un corte nuevo y cambian las cifras. El corte se arma en `data/raw/_extraccion_nueva` y solo reemplaza al vigente cuando está completo y validado: si algo falla, `data/raw` queda como estaba. `python data/probar_descargar_fuentes.py` lo comprueba con datos sintéticos en una carpeta temporal. No contienen datos de personas físicas: las tiendas son comercios con licencia pública. Las referencias en formato APA están en `docs/00_Analisis_Inicial.md` y en el informe.

## Estructura del repositorio

```
INF432_PF_Bruno_Cortez_Villarroel/
├── README.md · .gitignore · .env.example
├── data/
│   ├── raw/                  fuentes originales + manifiesto SHA-256
│   ├── processed/            perfilado de las fuentes (perfilado_fuentes.md/.json)
│   ├── descargar_fuentes.py  descarga y extracción reproducible
│   ├── probar_descargar_fuentes.py  autoprueba de la extracción con datos sintéticos
│   └── perfilar_fuentes.py   perfilado de calidad de los archivos del manifiesto
├── sql/
│   ├── 00_base_y_esquemas/   base, esquemas, tablas y procedimientos de control, procedimiento maestro
│   ├── 01_bronze/            tablas crudas y un procedimiento de carga por fuente
│   ├── 02_silver/            tablas limpias, 28 reglas de calidad y silver.usp_cargar_plata
│   ├── 03_gold/              estrella (7 hechos, 12 dimensiones), carga, vistas de minería y diccionario
│   ├── 04_consultas/         6 consultas analíticas (ROLLUP, CUBE y funciones de ventana)
│   ├── 05_pruebas/           prueba de la carga de Oro ante correcciones históricas (se deshace al terminar)
│   └── ejecutar_todo.sql     reconstrucción completa en orden
├── mineria/
│   ├── requirements.txt · ambar.py (conexión segura, lectura y escritura en Oro, métricas)
│   ├── 01_prophet.ipynb · 02_arima_y_comparacion.ipynb
│   ├── 03_kmeans_segmentacion.ipynb · 04_arbol_decision_riesgo.ipynb
│   └── figuras/              gráficos generados por los notebooks
├── powerbi/                  INF432_PF_Bruno_Cortez_Villarroel_Informes.pbix y .pdf
└── docs/                     informe, bitácora ETL, diapositivas, análisis inicial, evidencias de ejecución
```

## Requisitos

- Windows con **SQL Server 2019 o superior** (probado en SQL Server 2019 Express, instancia `.\SQLEXPRESS`) y autenticación integrada de Windows.
- `sqlcmd` y el controlador **ODBC Driver 17 for SQL Server** (o 18).
- **Python 3.11**.
- **Power BI Desktop** (probado con la versión 2.159 de Microsoft Store).
- La cuenta de servicio de SQL Server debe poder **leer** la carpeta `data\raw`, porque `BULK INSERT` lee los archivos desde el servidor.
- Los archivos de `data\raw` no deben cambiar ni un byte: la capa Bronce compara su SHA-256 con `data\raw\manifiesto_fuentes.csv`. El archivo `.gitattributes` impide que Git convierta sus finales de línea al clonar.

## Cómo reconstruir todo desde cero

Todos los comandos se ejecutan en PowerShell, desde la raíz del repositorio.

**1. Data warehouse (Bronce → Plata → Oro)**: crea `DW_AMBAR`, todos los objetos y una carga completa. Tarda unos 3 minutos.

```powershell
$env:RUTA_DATOS = "$PWD\data\raw"
sqlcmd -S .\SQLEXPRESS -E -b -f 65001 -i sql\ejecutar_todo.sql
```

El script es re-ejecutable: una segunda ejecución vuelve a cargar todo sin duplicar nada. La capa Oro informa 0 filas insertadas y 0 actualizadas. Para cargar de nuevo sin recrear objetos:

```powershell
sqlcmd -S .\SQLEXPRESS -E -d DW_AMBAR -Q "EXEC control.usp_carga_completa"
```

Cada carga deja su lote, sus pasos, sus cifras de control (`control.vw_cifras_control`), los rechazos por regla (`control.rechazo`) y la bitácora de transformaciones (`control.bitacora_transformacion`).

**2. Entorno de Python y conexión**

```powershell
python -m venv .venv
.venv\Scripts\python -m pip install -r mineria\requirements.txt
Copy-Item .env.example .env
```

`.env` guarda el servidor y la base, y no se sube a GitHub. Por defecto la conexión usa autenticación integrada de Windows, sin contraseña, y va cifrada (`Encrypt=yes`). Los notebooks leen el esquema `gold` con `ambar.leer_oro`, que rechaza las consultas que nombran bronze, silver o control. Es una ayuda contra errores, no un permiso: la conexión usa la misma identidad que carga el DW. Para un aislamiento real, `.env` debe usar una identidad de SQL Server con permisos solo sobre el esquema `gold`.

**3. Minería**: ejecutar los notebooks en orden; el 02 usa el resultado del 01.

```powershell
cd mineria
..\.venv\Scripts\python -m nbconvert --to notebook --execute --inplace 01_prophet.ipynb 02_arima_y_comparacion.ipynb 03_kmeans_segmentacion.ipynb 04_arbol_decision_riesgo.ipynb
cd ..
```

Los resultados se guardan en `gold.dim_modelo`, `gold.fact_pronostico`, `gold.fact_metrica_modelo`, `gold.dim_segmento`, `gold.fact_segmento_tienda` y `gold.fact_riesgo_tienda`. Los notebooks usan semilla fija (42) y rutas relativas. El 02 se detiene si las 52 semanas de prueba de Prophet no son, fecha por fecha, las suyas (hay que ejecutar antes el 01). El 03 se detiene si la nueva partición no reparte las tiendas como la que se revisó: antes de publicar hay que revisar los nombres, las descripciones y los niveles de servicio en `NOMBRES`, en el mismo notebook.

**4. Power BI**: abrir `powerbi\INF432_PF_Bruno_Cortez_Villarroel_Informes.pbix` y pulsar **Actualizar**. El modelo importa solo tablas del esquema `gold` de `DW_AMBAR` en `.\SQLEXPRESS`. Si el servidor es otro, cámbielo en *Transformar datos → Configuración del origen de datos*.

## Verificación rápida

```powershell
sqlcmd -S .\SQLEXPRESS -E -d DW_AMBAR -W -Q "SELECT lote_id, estado, mensaje FROM control.lote_carga; SELECT tramo, entidad, resultado FROM control.vw_cifras_control WHERE lote_id = (SELECT MAX(lote_id) FROM control.lote_carga);"
```

Resultado esperado: cada lote `EXITOSO` y todas las cifras de control en `CUADRA`. Los registros de las ejecuciones que respaldan el informe están en `docs/evidencias/`.

Pruebas automáticas (ninguna cambia los datos):

```powershell
.venv\Scripts\python data\probar_descargar_fuentes.py
.venv\Scripts\python mineria\ambar.py
sqlcmd -S .\SQLEXPRESS -E -b -d DW_AMBAR -i sql\05_pruebas\01_prueba_oro_correcciones.sql
```

La primera prueba la extracción y la publicación del corte con datos sintéticos en una carpeta temporal. La segunda, las métricas y el rechazo de consultas a otros esquemas. La tercera ejecuta la carga de Oro dos veces dentro de una transacción que se deshace: una repetición sin cambios y una corrección histórica de una tienda, un producto y un proveedor.

## Resultados principales (carga del 2026-12-06)

- 769 462 filas de fuente → 70 947 duplicados exactos descartados y registrados (USD 15,06 M) → **698 515 líneas** en `gold.fact_ventas` (USD 146,70 M y 7,68 M de litros). Las cifras cuadran en las tres capas.
- Serie de pronóstico: **308 semanas** completas (2021-01-04 a 2026-11-23).
- Los resultados de cada modelo y la recomendación para cada decisión se presentan en el informe (`docs/`) y en la página correspondiente de Power BI.

## Seguridad y ética

- Sin contraseñas ni cadenas de conexión con credenciales en el repositorio (`.env` está en `.gitignore`).
- Conexión cifrada y autenticación integrada de Windows por defecto.
- Sin datos personales identificables: las fuentes describen comercios con licencia, no personas.

## Uso de inteligencia artificial

Declarado en el «Anexo B · Declaración de uso de inteligencia artificial y fuentes» del informe técnico: el código, la ejecución y los borradores de los documentos se hicieron con Claude (Anthropic) a través de Claude Code, con los requisitos y las reglas que fijó el grupo.

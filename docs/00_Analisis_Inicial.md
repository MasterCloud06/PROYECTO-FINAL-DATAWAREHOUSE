# ÁMBAR · Análisis inicial del proyecto final INF432

Sistema de soporte a la decisión (DSS) **ÁMBAR**: distribución mayorista de bebidas espirituosas a las tiendas con licencia del condado de Johnson, Iowa (EE. UU.). Es un escenario construido sobre datos públicos.

> Datos del grupo: Jesus Anthony Bruno Stroebel (220000581), Miguel Angel Cortez Aldana (220001057) y Fernando Kenji Villarroel Henzan (220030464); docente Oscar Abuawad; entrega el 7 de diciembre de 2026. El grupo no tiene número asignado, así que el repositorio y los archivos llevan los apellidos: `INF432_PF_Bruno_Cortez_Villarroel`.

---

## A. Análisis del enunciado y de la rúbrica

### A.1 Requisitos obligatorios (R1–R9 y reglas de datos)

| Código | Requisito (resumen del enunciado) | Cómo se cumple en ÁMBAR | Evidencia |
|---|---|---|---|
| R1 | Matriz con al menos 3 decisiones: decisor, frecuencia, KPI con fórmula, pregunta, datos de Oro y técnica; cada algoritmo y página apunta a una fila | 4 decisiones (D1–D4), sección F | Este documento, informe §3 |
| R2 | Base con un esquema por capa y otro de control; cada fuente se carga sin cambios en Bronce con un procedimiento | `DW_AMBAR` con `bronze`, `silver`, `gold` y `control`; `bronze.usp_cargar_ventas/productos/tiendas/censo` (BULK INSERT a NVARCHAR, SHA-256 y filas contra el manifiesto) | `sql/01_bronze`, `control.cifra_control` (FUENTE->BRONCE) |
| R3 | Un procedimiento de Bronce a Plata: tipos, estandarización, duplicados con regla documentada, filas inválidas registradas, cifras de control | `silver.usp_cargar_plata`; 28 reglas en `control.regla_calidad`; rechazos con la fila original en JSON en `control.rechazo`; correcciones en `control.bitacora_transformacion` | `sql/02_silver`, cifras BRONCE->PLATA |
| R4 | Matriz de bus, grano, ≥1 hecho y ≥4 dimensiones, fecha generada, claves sustitutas, miembro desconocido, FK, índices, diccionario; carga re-ejecutable con SCD1 (SCD2 se valora) y cifras; bitácora ETL | 7 hechos y 12 dimensiones; `dim_fecha` generada; clave -1 en todas las dimensiones; SCD2 en producto, tienda y proveedor; `gold.usp_cargar_oro` con MERGE; `gold.vw_diccionario_datos` | `sql/03_gold`, `docs/…_Bitacora_ETL.pdf` |
| R5 | ≥5 consultas sobre Oro con subtotales (OLAP) y funciones de ventana; vistas para minería | Consultas en `sql/04_consultas`; vistas `gold.vw_serie_semanal_litros`, `vw_mineria_tiendas_rfm`, `vw_mineria_tiendas_riesgo` | `sql/04_consultas`, `sql/03_gold/05_vistas.sql` |
| R6 | Prophet y ARIMA en la misma serie y comparados; dos algoritmos más del curso; solo datos de Oro; resultados de vuelta a Oro | Prophet, ARIMA(3,0,0) con 7 pares de Fourier y regresores de feriados, e ingenuo estacional sobre litros semanales; k-means (D2) y árbol de decisión (D4); escriben en `gold.fact_pronostico`, `fact_metrica_modelo`, `fact_segmento_tienda`, `fact_riesgo_tienda` | `mineria/*.ipynb` |
| R7 | Power BI solo sobre Oro, modelo igual a la estrella, DAX propias, ≥5 páginas, cada una con su decisión | 5 páginas conectadas a `DW_AMBAR.gold` | `powerbi/` |
| R8 | Para cada decisión: respuesta, recomendación, impacto, puesta en marcha y monitoreo | Informe §10 | Informe |
| R9 | Reconstrucción en base vacía con los scripts en orden; notebooks de principio a fin, semillas fijas, rutas relativas | `sql/ejecutar_todo.sql` + `control.usp_carga_completa`; notebooks con semilla 42 y conexión por variables de entorno | `docs/evidencias/ejecucion_*.txt` |
| Datos | ≥2 fuentes heterogéneas; ≥1 dimensión de más de una fuente o con limpieza real | 4 archivos de 2 publicadores en 3 formatos; `dim_producto` (ventas + catálogo) y `dim_tienda` (ventas + registro de licencias) | Sección D |
| Datos | Transacciones con fecha; serie con ≥36 períodos; hecho principal con ≥5 000 filas | 308 semanas completas (2021-01-04 a 2026-11-23); `fact_ventas` con 698 515 líneas | `gold.vw_serie_semanal_litros` |
| Datos | Origen citable (APA y licencia); sin DW ya construido ni datasets de las lecciones | Iowa Data Hub (CC BY 4.0) y U.S. Census Bureau (dominio público); el DW se diseñó desde cero | Sección D |
| Ética | Sin datos personales identificables | Las fuentes no traen personas físicas: las tiendas son comercios con licencia pública (nombre comercial, dirección del local). Se conservan; no hay nombres de personas, documentos, teléfonos ni correos | Informe §4 |

### A.2 Condiciones de evaluación y descuentos que guían el trabajo

- **Rúbrica (100 pts)**: decisión y requerimientos 10, Bronce y Plata 12, Oro 14, consultas 5, Prophet 12, ARIMA y comparación 8, otros dos algoritmos 10, Power BI 12, decisiones y despliegue 5, repositorio, documento y reproducibilidad 7, defensa individual 5.
- **Descuentos críticos**: sin Prophet −30; sin ARIMA −10; capas que no se reconstruyen o notebooks que no corren → criterio 8 = 0 y −5; Power BI conectado a Bronce, Plata o archivos → criterio 6 tope «Suficiente»; cualquier R1–R9 incumplido → tope «Suficiente» en su criterio; DW prefabricado o dataset de las lecciones → criterios 2 y 3 sin calificar.
- **Formatos**: informe de 20 a 30 páginas sin anexos con la plantilla; bitácora ETL propia; 14 a 18 diapositivas con la plantilla y ningún texto de contenido menor a 14 pt; defensa de 20 + 10 minutos con demostración en vivo posible (carga completa, consulta, notebook, actualización del informe).
- **Repositorio**: `INF432_PF_G##` según el enunciado (sin número de grupo asignado: `INF432_PF_Bruno_Cortez_Villarroel`), etiqueta `entrega-final`, commits de todos los integrantes, sin credenciales ni archivos de más de 100 MB. El grupo sube el repositorio; aquí no se publica nada.

### A.3 Discrepancia detectada en el enunciado

La lista de verificación del Anexo B pide «al menos 5 a 10 hechos y 12 a 15 dimensiones», mientras R4 y la rúbrica piden «al menos 1 hecho y 4 dimensiones». ÁMBAR cumple ambos: **7 hechos y 12 dimensiones**, todos con uso en una decisión. Conviene confirmarlo con el docente.

---

## B. Tres propuestas de proyecto

| | B1 · Comercio: distribución mayorista de licores | B2 · Salud: egresos hospitalarios | B3 · Transporte: viajes urbanos |
|---|---|---|---|
| Organización (escenario) | Oficina regional de la distribuidora estatal de licores de Iowa que atiende a las tiendas con licencia del condado de Johnson | Red hospitalaria regional que planifica camas y personal | Autoridad de taxis o flota urbana que planifica oferta por zona |
| Fuentes candidatas | Iowa Liquor Sales, Products y Stores (Iowa Data Hub) + estimaciones de población por condado (U.S. Census Bureau) | Egresos hospitalarios desidentificados de un portal estatal de salud (p. ej., NY SPARCS en health.data.ny.gov) + población | Registros de viajes de la NYC TLC (Parquet mensual) + clima diario de NOAA |
| Hecho principal | Línea de factura mayorista (diaria) | Egreso hospitalario | Viaje |
| Serie a pronosticar | Litros semanales despachados | Egresos semanales | Viajes diarios o semanales |
| Clientes para segmentar o clasificar | 111 tiendas con historial de compras | Pacientes desidentificados (sin historial longitudinal) | Zonas, no clientes |
| Problemas de calidad reales | Duplicados en la fuente, cambio de formato de factura, litros truncados, direcciones faltantes, tiendas renombradas | Códigos CIE, campos suprimidos por privacidad | Viajes con tarifas o duraciones imposibles |
| Riesgos | Ninguno de licencia ni de privacidad; volumen manejable | Datos sensibles; supresión de campos; licencias variables | Volumen de cientos de MB por mes frente al límite de 10 GB de SQL Server Express |

### Puntuación (1 = débil, 5 = fuerte)

| Criterio | Peso | B1 | B2 | B3 |
|---|---:|---:|---:|---:|
| Datos públicos, licencia clara y descarga reproducible | 20 % | 5 | 3 | 5 |
| Historia (≥36 períodos) y volumen (≥5 000 filas) | 15 % | 5 | 4 | 5 |
| Fuentes heterogéneas que se integran en una dimensión | 15 % | 5 | 3 | 4 |
| Limpieza real que lucir en Plata | 10 % | 5 | 3 | 4 |
| Encaje con los 4 algoritmos (pronóstico, segmentación, clasificación) | 20 % | 5 | 3 | 3 |
| Decisores y KPIs claros | 10 % | 5 | 4 | 4 |
| Ética, privacidad y factibilidad técnica | 10 % | 5 | 2 | 3 |
| **Total ponderado** | | **5,00** | **3,15** | **4,05** |

Las propuestas B2 y B3 se evaluaron con su documentación pública, sin descargar sus datos.

---

## C. Selección justificada: B1 (comercio)

1. **Datos oficiales, abiertos y verificables**: cuatro archivos públicos con licencia citada, descargados por un script reproducible con SHA-256 registrado.
2. **Integración real**: dos publicadores y tres formatos (CSV, JSON Lines y CSV ancho en latin-1 del Censo). `dim_producto` y `dim_tienda` combinan dos fuentes cada una.
3. **Calidad imperfecta, que justifica la capa Plata**: 70 947 líneas duplicadas exactas (126 días publicados dos veces), dos formatos de número de factura, litros truncados desde 2025, 933 líneas sin dirección y nombres de tiendas y productos que cambian con el tiempo (base del SCD2).
4. **Encaje con los 4 algoritmos**: serie semanal con estacionalidad anual y feriados para Prophet y ARIMA (el ciclo anual entra como términos de Fourier); 111 tiendas con historial para k-means (segmentación) y árbol de decisión (riesgo de caída de compras).
5. **Alcance acotado y defendible**: un condado (FIPS 19103) con 769 462 filas de fuente; cabe con holgura en SQL Server Express y la carga completa se ejecuta en minutos.

---

## D. Fuentes de datos verificadas

| # | Fuente | Publicador y licencia | Formato | Archivo en `data/raw` | Filas | Período |
|---|---|---|---|---|---:|---|
| 1 | Iowa Liquor Sales (un dataset por año, ids 1258 a 1263) | Iowa Department of Revenue, Iowa Data Hub · CC BY 4.0 | CSV, 23 columnas | `ventas/iowa_ventas_johnson_2021..2026.csv` | 769 462 | 2021-01-01 a 2026-11-30, tiendas del condado de Johnson |
| 2 | Iowa Liquor Products (id 1029) | Iowa Department of Revenue, Iowa Data Hub · CC BY 4.0 | JSON Lines | `productos/iowa_productos_20261206.jsonl` | 14 124 | Catálogo vigente al 2026-12-06 |
| 3 | Iowa Liquor Stores (id 1028) | Iowa Department of Revenue, Iowa Data Hub · CC BY 4.0 | CSV con geometría WKT | `tiendas/iowa_tiendas_20261206.csv` | 3 122 | Registro vigente al 2026-12-06 |
| 4 | County Population Totals 2020-2025 (CO-EST2025-ALLDATA) | U.S. Census Bureau · dominio público | CSV ancho, latin-1 | `censo/co-est2025-alldata.csv` | 3 195 | 2020 a 2025 (al 1 de julio) |

- Descarga: `python data/descargar_fuentes.py` (endpoint `https://data.iowa.gov/api/dataset-download?path=datasets%2F{id}%2Frows.{csv|json}` y `https://www2.census.gov/programs-surveys/popest/datasets/2020-2025/counties/totals/co-est2025-alldata.csv`). El año 2025 se extrae de la exportación JSON porque la exportación CSV de ese dataset llegó vacía; el script lo documenta.
- `data/raw/manifiesto_fuentes.csv` guarda bytes, filas, SHA-256, fecha de extracción y el importe total de cada archivo. Bronce rechaza la carga si algo no coincide.
- Perfilado completo: `data/processed/perfilado_fuentes.md` (generado por `data/perfilar_fuentes.py`).

**Referencias (APA 7)**

- Iowa Department of Revenue. (2026a). *Iowa liquor sales* [Conjunto de datos]. Iowa Data Hub. Recuperado el 6 de diciembre de 2026, de https://data.iowa.gov
- Iowa Department of Revenue. (2026b). *Iowa liquor products* [Conjunto de datos]. Iowa Data Hub. Recuperado el 6 de diciembre de 2026, de https://data.iowa.gov
- Iowa Department of Revenue. (2026c). *Iowa liquor stores* [Conjunto de datos]. Iowa Data Hub. Recuperado el 6 de diciembre de 2026, de https://data.iowa.gov
- U.S. Census Bureau. (2026). *County population totals and components of change: 2020-2025* (CO-EST2025-ALLDATA) [Conjunto de datos]. https://www2.census.gov/programs-surveys/popest/datasets/2020-2025/counties/totals/

---

## E. Arquitectura propuesta

```
data/raw (CSV, JSONL, CSV latin-1) + manifiesto SHA-256
        │  BULK INSERT vía vistas (metadatos por SESSION_CONTEXT)
        ▼
bronze.*   copia fiel en NVARCHAR + lote, archivo y fecha de extracción
        │  silver.usp_cargar_plata (una transacción)
        ▼
silver.*   tipado, estandarizado, sin duplicados exactos, reglas V/P/T/C
        │  gold.usp_cargar_oro (MERGE idempotente, SCD1 y SCD2)
        ▼
gold.*     estrella: 7 hechos, 12 dimensiones, vistas de minería y diccionario
        │                                               ▲
        ├──► Python (Prophet, ARIMA, k-means, árbol) ───┘ resultados a gold.fact_*
        └──► Power BI (5 páginas, solo esquema gold)

control.*  lotes, pasos, cifras de control, reglas, rechazos, bitácora y errores
           control.usp_carga_completa orquesta las tres capas
```

- **Plataforma**: SQL Server 2019 Express (`.\SQLEXPRESS`, autenticación integrada de Windows), Python 3.11 en `.venv`, Power BI Desktop.
- **Seguridad**: sin contraseñas en el repositorio; Python lee servidor y base de variables de entorno (`.env`, excluido de git; plantilla en `.env.example`) y se conecta con cifrado TLS.
- **Reproducibilidad**: `sql/ejecutar_todo.sql` crea la base y todos los objetos y ejecuta la carga; cada script es re-ejecutable.

---

## F. Matriz de decisiones y matriz de bus

### F.1 Matriz de decisiones

| Código | Decisión | Decisor | Frecuencia | KPI y fórmula | Pregunta analítica | Datos de Oro | Técnica | Página de Power BI |
|---|---|---|---|---|---|---|---|---|
| D1 | Cuántos litros preparar y despachar cada semana (personal de almacén, camiones e inventario de seguridad) | Jefe de logística y almacén | Semanal (plan a 13 semanas, revisión cada lunes) | **WAPE** = Σ\|real − pronóstico\| / Σ real × 100; **litros semanales** = Σ litros de la semana | ¿Cuántos litros se despacharán en las próximas 13 semanas y con qué margen de error? | `vw_serie_semanal_litros`, `fact_pronostico`, `fact_metrica_modelo`, `dim_fecha` | Prophet vs. ARIMA con Fourier vs. ingenuo estacional; descomposición de la serie | 4 · Pronósticos |
| D2 | Qué nivel de servicio dar a cada tienda (frecuencia de visita, prioridad de entrega y surtido sugerido) | Gerente comercial regional | Trimestral | **Participación de venta del segmento** = venta 12 m del segmento / venta 12 m total × 100; **ticket promedio** = venta / pedidos | ¿Qué grupos de tiendas compran de forma parecida y cuánto aporta cada grupo? | `vw_mineria_tiendas_rfm`, `fact_segmento_tienda`, `dim_segmento`, `dim_tienda` | k-means (con silueta para elegir k) | 3 · Clientes y segmentación; 5 · Inteligencia de negocio |
| D3 | Qué categorías, familias y productos priorizar en el surtido y en la negociación con proveedores | Jefe de categorías y compras | Mensual | **Crecimiento interanual** = (venta período − venta mismo período año anterior) / venta año anterior × 100; **concentración de Pareto** = % de productos que suman el 80 % de la venta | ¿Qué familias crecen o caen y qué productos concentran la venta? | `fact_ventas`, `dim_producto`, `dim_categoria`, `dim_proveedor`, `dim_fecha` | Consultas OLAP (ROLLUP, CUBE) y funciones de ventana | 1 · Resumen ejecutivo; 2 · Análisis temporal y productos |
| D4 | A qué tiendas visitar primero porque es probable que reduzcan sus compras | Gerente comercial y ejecutivos de cuenta | Mensual | **Tasa de caída** = tiendas con venta del trimestre siguiente < 50 % del mismo trimestre del año anterior / tiendas evaluadas × 100; **sensibilidad (recall)** del modelo | ¿Qué tiendas tienen alta probabilidad de caer en los próximos 3 meses y por qué? | `vw_mineria_tiendas_riesgo`, `fact_ventas_tienda_mes`, `fact_riesgo_tienda`, `dim_nivel_riesgo` | Árbol de decisión (clasificación con validación temporal) | 5 · Inteligencia de negocio |

Las recomendaciones de cada decisión se escriben con los resultados reales de los modelos y consultas, en el informe (§10).

### F.2 Matriz de bus (hechos × dimensiones)

| Hecho (grano) | fecha | tienda | producto | categoría | proveedor | geografía | condado | modelo | serie | métrica | segmento | nivel de riesgo | Decisión |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `fact_ventas` (línea de factura) | ✔ | ✔ | ✔ | ✔ | ✔ | ✔ | | | | | | | D1, D3 |
| `fact_ventas_tienda_mes` (tienda-mes, denso) | ✔ | ✔ | | | | ✔ | | | | | | | D4 |
| `fact_poblacion_condado` (condado-año) | ✔ | | | | | | ✔ | | | | | | D3 (litros vendidos por habitante) |
| `fact_pronostico` (modelo-serie-semana) | ✔ | | | | | | | ✔ | ✔ | | | | D1 |
| `fact_metrica_modelo` (modelo-métrica-conjunto-corte) | | | | | | | | ✔ | | ✔ | | | D1, D2, D4 |
| `fact_segmento_tienda` (tienda-modelo-corte) | ✔ | ✔ | | | | | | ✔ | | | ✔ | | D2 |
| `fact_riesgo_tienda` (tienda-modelo-corte) | ✔ | ✔ | | | | | | ✔ | | | | ✔ | D4 |

Dimensiones conformadas: `dim_fecha` y `dim_tienda` son compartidas por varios hechos y permiten cruzar ventas, segmentos y riesgo en Power BI.

---

## G. Plan de desarrollo

| Fase | Entregable | Estado |
|---|---|---|
| 1. Fuentes | Descarga reproducible, manifiesto SHA-256, perfilado | Hecho |
| 2. Bronce | Tablas crudas y un procedimiento por fuente con cifras FUENTE->BRONCE | Hecho |
| 3. Plata | Procedimiento único, 28 reglas, rechazos y bitácora con cifras BRONCE->PLATA | Hecho |
| 4. Oro | Estrella, SCD1/SCD2, miembro desconocido, vistas de minería, diccionario y cifras PLATA->ORO | Hecho |
| 5. Orquestación | `control.usp_carga_completa`, `ejecutar_todo.sql`, reconstrucción en base vacía y dos cargas seguidas | Hecho: `docs/evidencias/ejecucion_1_base_vacia.txt` y `ejecucion_2_repeticion.txt` |
| 6. Consultas | ≥5 consultas OLAP y de ventana ligadas a D1–D4 | Hecho: 6 consultas en `sql/04_consultas/`, salida en `docs/evidencias/consultas_resultados.txt` |
| 7. Minería | 4 notebooks (Prophet, ARIMA y comparación, k-means, árbol) que escriben en Oro | Hecho: notebooks ejecutados, logs en `docs/evidencias/` |
| 8. Power BI | 5 páginas conectadas a Oro, medidas DAX, PDF | Hecho: `.pbip`, `.pbix`, PDF y capturas en `powerbi/` |
| 9. Documentos | Informe, bitácora ETL, diapositivas y README | Hecho |
| 10. Cierre | Auditoría de cumplimiento y guía de defensa | Hecho: `docs/01_Auditoria_Cumplimiento.md` y `docs/02_Guia_Defensa.md` |

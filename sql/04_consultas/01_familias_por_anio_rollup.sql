/* =====================================================================
   ÁMBAR · INF432 · 04_consultas/01_familias_por_anio_rollup.sql
   C1 · Evolución de la venta por familia de producto (ROLLUP + LAG)
   Decisión: D3 · Qué familias priorizar en el surtido y en la negociación
             con proveedores (jefe de categorías, mensual).
   Pregunta: ¿Qué familias crecen o caen frente al año anterior y cuánto
             pesa cada una en la venta del año?
   Técnica:  GROUP BY ROLLUP(anio, familia) da el detalle, el subtotal por
             año y el total general; GROUPING() etiqueta los subtotales;
             SUM() OVER calcula la participación dentro del año y LAG() la
             variación interanual. Se compara enero-noviembre de cada año
             porque 2026 llega hasta el 30 de noviembre.
   KPI:      crecimiento interanual = (venta año − venta año anterior) /
             venta año anterior × 100.
   ===================================================================== */
USE DW_AMBAR;
SET NOCOUNT ON;

WITH cubo AS (
    SELECT d.anio, c.familia,
           GROUPING(d.anio)    AS g_anio,
           GROUPING(c.familia) AS g_familia,
           SUM(f.venta_usd)    AS venta_usd,
           SUM(f.litros)       AS litros
    FROM gold.fact_ventas f
    JOIN gold.dim_fecha d     ON d.fecha_key = f.fecha_key
    JOIN gold.dim_categoria c ON c.categoria_key = f.categoria_key
    WHERE d.mes <= 11                                   -- mismo período en todos los años
    GROUP BY ROLLUP (d.anio, c.familia)
)
SELECT CASE WHEN g_anio = 1 THEN N'Total 2021-2026' ELSE CONVERT(NVARCHAR(4), anio) END              AS anio,
       CASE WHEN g_anio = 1 THEN N'— Total general —' WHEN g_familia = 1 THEN N'— Subtotal del año —' ELSE familia END                         AS familia,
       CONVERT(DECIMAL(14,0), venta_usd)                                                             AS venta_usd_ene_nov,
       CONVERT(DECIMAL(14,0), litros)                                                                AS litros_ene_nov,
       CONVERT(DECIMAL(5,1), 100.0 * venta_usd
             / MAX(CASE WHEN g_familia = 1 THEN venta_usd END) OVER (PARTITION BY g_anio, anio))   AS participacion_pct,
       CONVERT(DECIMAL(6,1), 100.0 * (venta_usd / NULLIF(LAG(venta_usd) OVER (PARTITION BY g_anio, g_familia, familia ORDER BY anio), 0) - 1))
                                                                                                    AS variacion_interanual_pct
FROM cubo
ORDER BY g_anio, anio, g_familia, venta_usd DESC;

/* ---------------------------------------------------------------------
   Resultado (carga completa del 2026-12-06; detalle en docs/evidencias/consultas_resultados.txt)
   Interpretación: en enero-noviembre de 2026 la venta fue de USD 22,49 M (+4,3 % frente a 2025)
   y 1,15 M de litros (+2,1 %), después de dos años de caída (−2,7 % en 2024 y −5,0 % en 2025).
   Whisky (31,7 %) y vodka (23,8 %) suman más de la mitad de la venta todos los años.
   Ganan peso los licores y cordiales (de 11,9 % en 2021 a 14,1 % en 2026; +8,1 % este año)
   y las especialidades (+17,0 %); caen los cócteles listos (−10,0 % tras +15,9 % en 2025),
   la ginebra (−4,8 %) y el tequila y mezcal (−2,5 %), que había subido de 8,3 % a 11,2 %
   de participación entre 2021 y 2025. El brandy bajó de 5,7 % a 2,7 % de la venta.
   Recomendación (D3): asegurar disponibilidad de whisky y vodka; ampliar surtido de licores
   y cordiales; revisar con los proveedores la rotación de cócteles listos y ginebra antes de
   nuevas compras; reducir la profundidad de inventario de brandy.
   --------------------------------------------------------------------- */

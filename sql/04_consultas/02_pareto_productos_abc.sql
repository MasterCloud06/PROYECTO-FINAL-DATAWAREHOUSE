/* =====================================================================
   ÁMBAR · INF432 · 04_consultas/02_pareto_productos_abc.sql
   C2 · Pareto y clasificación ABC de productos (RANK + SUM OVER acumulada + ROLLUP)
   Decisión: D3 · Qué productos no pueden faltar en el almacén y cuáles
             revisar en la lista de precios (jefe de categorías, mensual).
   Pregunta: ¿Cuántos productos concentran el 80 % de la venta de los
             últimos 12 meses?
   Técnica:  RANK() ordena los productos por venta; SUM() OVER con marco
             acumulado da el % acumulado; la clase ABC sale del % acumulado
             antes de cada producto (A < 80 %, B < 95 %, C resto); ROLLUP
             totaliza el resumen por clase.
   KPI:      concentración de Pareto = productos de clase A / productos con
             venta × 100.
   ===================================================================== */
USE DW_AMBAR;
SET NOCOUNT ON;

DECLARE @hasta DATE = (SELECT MAX(d.fecha) FROM gold.fact_ventas f JOIN gold.dim_fecha d ON d.fecha_key = f.fecha_key);
DECLARE @desde DATE = DATEADD(DAY, 1, DATEADD(MONTH, -12, @hasta));

IF OBJECT_ID('tempdb..#abc') IS NOT NULL DROP TABLE #abc;
WITH ventas AS (
    SELECT p.producto_id, SUM(f.venta_usd) AS venta_usd, SUM(f.litros) AS litros
    FROM gold.fact_ventas f
    JOIN gold.dim_fecha d    ON d.fecha_key = f.fecha_key
    JOIN gold.dim_producto p ON p.producto_key = f.producto_key
    WHERE d.fecha BETWEEN @desde AND @hasta
    GROUP BY p.producto_id
    HAVING SUM(f.venta_usd) > 0
),
acumulado AS (
    SELECT producto_id, venta_usd, litros,
           RANK() OVER (ORDER BY venta_usd DESC) AS ranking,
           100.0 * venta_usd / SUM(venta_usd) OVER () AS pct,
           100.0 * SUM(venta_usd) OVER (ORDER BY venta_usd DESC, producto_id ROWS UNBOUNDED PRECEDING)
                 / SUM(venta_usd) OVER () AS pct_acumulado
    FROM ventas
)
SELECT a.*, CASE WHEN a.pct_acumulado - a.pct < 80 THEN 'A'
                 WHEN a.pct_acumulado - a.pct < 95 THEN 'B' ELSE 'C' END AS clase_abc
INTO #abc
FROM acumulado a;

/* Resultado 1: los 15 productos que más venden */
SELECT TOP (15) x.ranking, x.producto_id, p.descripcion, p.familia, p.segmento_precio,
       CONVERT(DECIMAL(12,0), x.venta_usd) AS venta_usd_12m,
       CONVERT(DECIMAL(5,2), x.pct)        AS pct,
       CONVERT(DECIMAL(5,1), x.pct_acumulado) AS pct_acumulado, x.clase_abc
FROM #abc x
JOIN gold.dim_producto p ON p.producto_id = x.producto_id AND p.es_actual = 1
ORDER BY x.ranking;

/* Resultado 2: resumen por clase con total (ROLLUP) */
SELECT CASE WHEN GROUPING(clase_abc) = 1 THEN 'Total' ELSE clase_abc END AS clase_abc,
       COUNT(*)                                                         AS productos,
       CONVERT(DECIMAL(5,1), 100.0 * COUNT(*) / (SELECT COUNT(*) FROM #abc))  AS pct_productos,
       CONVERT(DECIMAL(14,0), SUM(venta_usd))                           AS venta_usd_12m,
       CONVERT(DECIMAL(5,1), SUM(pct))                                  AS pct_venta,
       @desde AS desde, @hasta AS hasta
FROM #abc
GROUP BY ROLLUP (clase_abc)
ORDER BY GROUPING(clase_abc), clase_abc;

/* ---------------------------------------------------------------------
   Resultado (12 meses: 2025-12-01 a 2026-11-30)
   Interpretación: 3 879 productos tuvieron venta. 637 productos (16,4 %) explican el 80,0 %
   de la venta (clase A, USD 20,0 M); en el otro extremo, 2 177 productos (56,1 % del surtido)
   aportan solo el 5,0 % (clase C, USD 1,25 M). Las tres presentaciones de Tito's Handmade
   Vodka encabezan la lista y juntas suman el 6,9 % de la venta.
   Recomendación (D3): nivel de servicio de inventario sin quiebres para los 637 productos A;
   revisión trimestral de los 2 177 productos C para depurarlos o pasarlos a pedido especial,
   liberando capital de trabajo y espacio de almacén.
   --------------------------------------------------------------------- */

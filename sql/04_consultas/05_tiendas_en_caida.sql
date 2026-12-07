/* =====================================================================
   ÁMBAR · INF432 · 04_consultas/05_tiendas_en_caida.sql
   C5 · Tiendas con mayor caída del último trimestre frente al mismo
        trimestre del año anterior (SUM OVER con marco, LAG, RANK, ROLLUP)
   Decisión: D4 · A qué tiendas visitar primero porque reducen sus compras
             (gerente comercial y ejecutivos de cuenta, mensual).
   Pregunta: ¿Qué tiendas compraron en los últimos 3 meses menos de la mitad
             que en los mismos meses del año anterior?
   Técnica:  sobre el snapshot denso tienda-mes, SUM() OVER (ROWS 2 PRECEDING)
             da la venta de 3 meses y LAG(…, 12) la del mismo trimestre del
             año anterior; RANK() ordena las caídas; ROLLUP cuenta las
             tiendas por canal y banda de variación.
   KPI:      tasa de caída = tiendas con variación < −50 % / tiendas evaluadas × 100.
   ===================================================================== */
USE DW_AMBAR;
SET NOCOUNT ON;

IF OBJECT_ID('tempdb..#trim') IS NOT NULL DROP TABLE #trim;
WITH m AS (
    SELECT f.tienda_id, f.mes_key,
           SUM(f.venta_usd) OVER (PARTITION BY f.tienda_id ORDER BY f.mes_key ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS venta_3m,
           SUM(f.es_activa * 1) OVER (PARTITION BY f.tienda_id ORDER BY f.mes_key ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS meses_activos_3m
    FROM gold.fact_ventas_tienda_mes f
),
c AS (
    SELECT m.*, LAG(m.venta_3m, 12) OVER (PARTITION BY m.tienda_id ORDER BY m.mes_key) AS venta_3m_anio_anterior
    FROM m
)
SELECT c.tienda_id, t.nombre_actual, t.canal, t.cadena, c.meses_activos_3m,
       c.venta_3m, c.venta_3m_anio_anterior,
       100.0 * (c.venta_3m / c.venta_3m_anio_anterior - 1) AS variacion_pct
INTO #trim
FROM c
JOIN gold.dim_tienda t ON t.tienda_id = c.tienda_id AND t.es_actual = 1
WHERE c.mes_key = (SELECT MAX(mes_key) FROM gold.fact_ventas_tienda_mes)   -- trimestre que cierra en el último mes cargado
  AND c.venta_3m_anio_anterior > 0;

/* Resultado 1: las 12 mayores caídas */
SELECT TOP (12) RANK() OVER (ORDER BY variacion_pct) AS ranking_caida,
       tienda_id, nombre_actual, canal, meses_activos_3m,
       CONVERT(DECIMAL(12,0), venta_3m) AS venta_ultimos_3m,
       CONVERT(DECIMAL(12,0), venta_3m_anio_anterior) AS venta_mismos_3m_anio_anterior,
       CONVERT(DECIMAL(6,1), variacion_pct) AS variacion_pct
FROM #trim
ORDER BY variacion_pct;

/* Resultado 2: tiendas por canal y banda de variación, con subtotales */
SELECT ISNULL(canal, N'Total') AS canal,
       COUNT(*) AS tiendas_evaluadas,
       SUM(CASE WHEN variacion_pct < -50 THEN 1 ELSE 0 END)               AS caida_mayor_50,
       SUM(CASE WHEN variacion_pct >= -50 AND variacion_pct < -10 THEN 1 ELSE 0 END) AS caida_10_a_50,
       SUM(CASE WHEN variacion_pct >= -10 AND variacion_pct <= 10 THEN 1 ELSE 0 END) AS estable,
       SUM(CASE WHEN variacion_pct > 10 THEN 1 ELSE 0 END)                AS crece_mas_10,
       CONVERT(DECIMAL(5,1), 100.0 * SUM(CASE WHEN variacion_pct < -50 THEN 1 ELSE 0 END) / COUNT(*)) AS tasa_caida_pct
FROM #trim
GROUP BY ROLLUP (canal)
ORDER BY GROUPING(canal), tiendas_evaluadas DESC;

/* ---------------------------------------------------------------------
   Resultado (septiembre-noviembre de 2026 frente a septiembre-noviembre de 2025)
   Interpretación: de 87 tiendas evaluadas, 7 (8,0 %) compraron menos de la mitad que un año
   antes y 4 de ellas no compraron nada en el trimestre (Lone Tree BP, Urban Fuel North Liberty,
   Kwik Spirits #537 y The Depot North Liberty). El canal farmacia es el más afectado: 2 de sus
   8 tiendas cayeron más de 50 % y otras 2 entre 43 % y 47 %. En cambio, 33 tiendas crecieron más
   de 10 %.
   Recomendación (D4): contactar este mes a las 7 tiendas con caída mayor al 50 %, confirmar si
   siguen operando (estado de la licencia) y la causa de la caída, empezando por las farmacias.
   El árbol de decisión del notebook 04 anticipa esta lista cada mes con tres meses de ventaja.
   --------------------------------------------------------------------- */

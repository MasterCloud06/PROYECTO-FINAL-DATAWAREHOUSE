/* =====================================================================
   ÁMBAR · INF432 · 03_gold/05_vistas.sql
   Vistas de la capa Oro para la minería (requisito R5). Los notebooks
   leen SOLO estas vistas; cada una apunta a una decisión de la matriz.
   ===================================================================== */
USE DW_AMBAR;
GO

/* D1 · Serie semanal para Prophet y ARIMA: litros netos por semana (lunes a domingo).
   Solo semanas completas dentro del periodo cargado; incluye regresores de calendario. */
CREATE OR ALTER VIEW gold.vw_serie_semanal_litros
AS
WITH lim AS (
    SELECT MIN(d.fecha) AS primera, MAX(d.fecha) AS ultima
    FROM gold.fact_ventas f JOIN gold.dim_fecha d ON d.fecha_key = f.fecha_key
),
semanas AS (
    SELECT d.inicio_semana,
           SUM(CASE WHEN d.es_dia_habil = 1 THEN 1 ELSE 0 END) AS dias_habiles,
           SUM(CASE WHEN d.es_feriado = 1 THEN 1 ELSE 0 END)   AS feriados,
           MAX(d.nombre_feriado)                                AS feriado
    FROM gold.dim_fecha d CROSS JOIN lim
    WHERE d.fecha_key <> -1 AND d.inicio_semana >= lim.primera AND DATEADD(DAY, 6, d.inicio_semana) <= lim.ultima
    GROUP BY d.inicio_semana
),
ventas AS (
    SELECT d.inicio_semana, SUM(f.litros) AS litros, SUM(f.venta_usd) AS venta_usd, SUM(f.botellas) AS botellas,
           COUNT(DISTINCT CASE WHEN f.es_devolucion = 0 THEN f.numero_factura END) AS facturas,
           COUNT(*) AS lineas, COUNT(DISTINCT t.tienda_id) AS tiendas
    FROM gold.fact_ventas f
    JOIN gold.dim_fecha d  ON d.fecha_key = f.fecha_key
    JOIN gold.dim_tienda t ON t.tienda_key = f.tienda_key
    GROUP BY d.inicio_semana
)
SELECT s.inicio_semana                                         AS semana,
       CONVERT(INT, CONVERT(CHAR(8), s.inicio_semana, 112))    AS semana_key,
       ISNULL(v.litros, 0)    AS litros,
       ISNULL(v.venta_usd, 0) AS venta_usd,
       ISNULL(v.botellas, 0)  AS botellas,
       ISNULL(v.facturas, 0)  AS facturas,
       ISNULL(v.lineas, 0)    AS lineas,
       ISNULL(v.tiendas, 0)   AS tiendas,
       s.dias_habiles, s.feriados, s.feriado
FROM semanas s
LEFT JOIN ventas v ON v.inicio_semana = s.inicio_semana;
GO

/* D2 · Variables de comportamiento por tienda a la fecha de corte (último día cargado), para k-means. */
CREATE OR ALTER VIEW gold.vw_mineria_tiendas_rfm
AS
WITH corte AS (
    SELECT MAX(d.fecha) AS fecha_corte FROM gold.fact_ventas f JOIN gold.dim_fecha d ON d.fecha_key = f.fecha_key
),
lineas AS (
    SELECT t.tienda_id, d.fecha, f.numero_factura, p.producto_id, f.venta_usd, f.litros, f.es_devolucion
    FROM gold.fact_ventas f
    JOIN gold.dim_fecha d    ON d.fecha_key = f.fecha_key
    JOIN gold.dim_tienda t   ON t.tienda_key = f.tienda_key
    JOIN gold.dim_producto p ON p.producto_key = f.producto_key
),
agg AS (
    SELECT l.tienda_id,
           MIN(l.fecha) AS primera_compra,
           MAX(CASE WHEN l.es_devolucion = 0 THEN l.fecha END) AS ultima_compra,
           COUNT(DISTINCT CASE WHEN l.es_devolucion = 0 AND l.fecha > DATEADD(MONTH, -12, c.fecha_corte) THEN l.numero_factura END) AS pedidos_12m,
           SUM(CASE WHEN l.fecha > DATEADD(MONTH, -12, c.fecha_corte) THEN l.venta_usd ELSE 0 END) AS venta_12m_usd,
           SUM(CASE WHEN l.fecha > DATEADD(MONTH, -12, c.fecha_corte) THEN l.litros ELSE 0 END)    AS litros_12m,
           SUM(CASE WHEN l.fecha >  DATEADD(MONTH, -24, c.fecha_corte)
                     AND l.fecha <= DATEADD(MONTH, -12, c.fecha_corte) THEN l.venta_usd ELSE 0 END) AS venta_12m_previos_usd,
           COUNT(DISTINCT CASE WHEN l.es_devolucion = 0 AND l.fecha > DATEADD(MONTH, -12, c.fecha_corte) THEN l.producto_id END) AS productos_distintos
    FROM lineas l CROSS JOIN corte c
    GROUP BY l.tienda_id
)
SELECT a.tienda_id, act.tienda_key AS tienda_key_actual, act.nombre_tienda, act.cadena, act.canal, act.ciudad,
       c.fecha_corte, CONVERT(INT, CONVERT(CHAR(8), c.fecha_corte, 112)) AS fecha_corte_key,
       DATEDIFF(DAY, a.ultima_compra, c.fecha_corte)   AS recencia_dias,
       DATEDIFF(MONTH, a.primera_compra, c.fecha_corte) AS antiguedad_meses,
       a.pedidos_12m, a.venta_12m_usd, a.litros_12m,
       CONVERT(DECIMAL(12,2), a.venta_12m_usd / NULLIF(a.pedidos_12m, 0)) AS ticket_promedio_usd,
       CONVERT(DECIMAL(10,2), a.venta_12m_usd / NULLIF(a.litros_12m, 0))  AS precio_medio_litro,
       a.productos_distintos, a.venta_12m_previos_usd,
       CONVERT(DECIMAL(9,2), 100.0 * (a.venta_12m_usd - a.venta_12m_previos_usd) / NULLIF(a.venta_12m_previos_usd, 0)) AS variacion_anual_pct
FROM agg a
CROSS JOIN corte c
JOIN gold.dim_tienda act ON act.tienda_id = a.tienda_id AND act.es_actual = 1;
GO

/* D4 · Una fila por tienda y mes de corte M (fin de mes), con variables calculadas solo con meses <= M.
   Etiqueta caida_siguiente_3m = 1 si la venta de M+1..M+3 es menor al 50 % de la de esos mismos meses
   del año anterior (M-11..M-9); NULL si M+3 todavía no ocurrió (filas a puntuar). */
CREATE OR ALTER VIEW gold.vw_mineria_tiendas_riesgo
AS
WITH m AS (
    SELECT f.tienda_id, d.fecha AS mes, f.venta_usd,
           ROW_NUMBER() OVER (PARTITION BY f.tienda_id ORDER BY f.mes_key) AS meses_historia,
           MAX(CASE WHEN f.es_activa = 1 THEN d.fecha END)
               OVER (PARTITION BY f.tienda_id ORDER BY f.mes_key ROWS UNBOUNDED PRECEDING)          AS ultimo_mes_activo,
           SUM(f.venta_usd) OVER (PARTITION BY f.tienda_id ORDER BY f.mes_key ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)  AS venta_3m,
           SUM(f.venta_usd) OVER (PARTITION BY f.tienda_id ORDER BY f.mes_key ROWS BETWEEN 5 PRECEDING AND 3 PRECEDING)  AS venta_3m_anterior,
           SUM(f.venta_usd) OVER (PARTITION BY f.tienda_id ORDER BY f.mes_key ROWS BETWEEN 11 PRECEDING AND CURRENT ROW) AS venta_12m,
           SUM(f.venta_usd) OVER (PARTITION BY f.tienda_id ORDER BY f.mes_key ROWS BETWEEN 14 PRECEDING AND 12 PRECEDING) AS venta_3m_hace_un_anio,
           SUM(f.venta_usd) OVER (PARTITION BY f.tienda_id ORDER BY f.mes_key ROWS BETWEEN 11 PRECEDING AND 9 PRECEDING)  AS venta_base_etiqueta,
           SUM(f.venta_usd) OVER (PARTITION BY f.tienda_id ORDER BY f.mes_key ROWS BETWEEN 1 FOLLOWING AND 3 FOLLOWING)   AS venta_sig_3m,
           COUNT(*)         OVER (PARTITION BY f.tienda_id ORDER BY f.mes_key ROWS BETWEEN 1 FOLLOWING AND 3 FOLLOWING)   AS meses_siguientes,
           SUM(CONVERT(INT, f.es_activa)) OVER (PARTITION BY f.tienda_id ORDER BY f.mes_key ROWS BETWEEN 11 PRECEDING AND CURRENT ROW) AS meses_activos_12m,
           SUM(f.pedidos)   OVER (PARTITION BY f.tienda_id ORDER BY f.mes_key ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)  AS pedidos_3m,
           SUM(CONVERT(INT, f.dias_con_pedido)) OVER (PARTITION BY f.tienda_id ORDER BY f.mes_key ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS dias_con_pedido_3m,
           AVG(CONVERT(DECIMAL(14,2), f.productos_distintos))
               OVER (PARTITION BY f.tienda_id ORDER BY f.mes_key ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)                AS productos_prom_3m,
           SUM(f.litros)    OVER (PARTITION BY f.tienda_id ORDER BY f.mes_key ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)  AS litros_3m,
           STDEV(f.venta_usd) OVER (PARTITION BY f.tienda_id ORDER BY f.mes_key ROWS BETWEEN 11 PRECEDING AND CURRENT ROW) AS desv_venta_12m,
           AVG(f.venta_usd) OVER (PARTITION BY f.tienda_id ORDER BY f.mes_key ROWS BETWEEN 11 PRECEDING AND CURRENT ROW)  AS prom_venta_12m
    FROM gold.fact_ventas_tienda_mes f
    JOIN gold.dim_fecha d ON d.fecha_key = f.mes_key
)
SELECT m.tienda_id, act.tienda_key AS tienda_key_actual, act.nombre_tienda, act.canal, act.cadena,
       EOMONTH(m.mes) AS fecha_corte, CONVERT(INT, CONVERT(CHAR(8), EOMONTH(m.mes), 112)) AS fecha_corte_key,
       m.meses_historia,
       DATEDIFF(MONTH, m.ultimo_mes_activo, m.mes) AS meses_sin_compra,
       m.venta_3m, m.venta_3m_anterior, m.venta_12m, m.venta_3m_hace_un_anio,
       m.meses_activos_12m, m.pedidos_3m, m.dias_con_pedido_3m, m.productos_prom_3m, m.litros_3m,
       CONVERT(DECIMAL(12,4), m.venta_3m / NULLIF(m.venta_3m_anterior, 0))     AS ratio_tendencia_3m,
       CONVERT(DECIMAL(12,4), m.venta_3m / NULLIF(m.venta_3m_hace_un_anio, 0)) AS ratio_interanual_3m,
       CONVERT(DECIMAL(12,4), m.desv_venta_12m / NULLIF(m.prom_venta_12m, 0))  AS cv_venta_12m,
       m.venta_base_etiqueta, m.venta_sig_3m,
       CASE WHEN m.meses_siguientes = 3
            THEN CASE WHEN m.venta_sig_3m < 0.5 * m.venta_base_etiqueta THEN 1 ELSE 0 END END AS caida_siguiente_3m
FROM m
JOIN gold.dim_tienda act ON act.tienda_id = m.tienda_id AND act.es_actual = 1
WHERE m.meses_historia >= 15            -- ventanas completas para todas las variables
  AND m.venta_base_etiqueta > 0;        -- la tienda compraba en el trimestre de comparación
GO
PRINT N'Vistas de minería listas.';
GO

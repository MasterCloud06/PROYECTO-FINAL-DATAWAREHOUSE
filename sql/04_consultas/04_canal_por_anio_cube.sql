/* =====================================================================
   ÁMBAR · INF432 · 04_consultas/04_canal_por_anio_cube.sql
   C4 · Venta, tiendas y ticket por canal y año (CUBE + GROUPING_ID + SUM OVER)
   Decisión: D2 · Qué nivel de servicio dar a cada grupo de tiendas
             (gerente comercial, trimestral).
   Pregunta: ¿Qué canales concentran la venta, cuántas tiendas tiene cada
             uno y cómo cambia su ticket promedio en el tiempo?
   Técnica:  GROUP BY CUBE(canal, anio) devuelve canal × año, el total por
             canal, el total por año y el total general en una sola pasada;
             GROUPING_ID identifica cada nivel; SUM() OVER da la participación
             del canal dentro de su año. Enero-noviembre de cada año.
   KPI:      ticket promedio = venta / pedidos; participación del canal =
             venta del canal / venta del año × 100.
   ===================================================================== */
USE DW_AMBAR;
SET NOCOUNT ON;

WITH cubo AS (
    SELECT t.canal, d.anio,
           GROUPING_ID(t.canal, d.anio) AS nivel,     -- 0 canal-año | 1 total canal | 2 total año | 3 total general
           COUNT(DISTINCT t.tienda_id)  AS tiendas,
           COUNT(DISTINCT CASE WHEN f.es_devolucion = 0 THEN f.numero_factura END) AS pedidos,
           SUM(f.venta_usd)             AS venta_usd,
           SUM(f.litros)                AS litros
    FROM gold.fact_ventas f
    JOIN gold.dim_fecha d  ON d.fecha_key = f.fecha_key
    JOIN gold.dim_tienda t ON t.tienda_key = f.tienda_key
    WHERE d.mes <= 11
    GROUP BY CUBE (t.canal, d.anio)
)
SELECT CASE nivel WHEN 0 THEN N'Canal × año' WHEN 1 THEN N'Total del canal' WHEN 2 THEN N'Total del año' ELSE N'Total general' END AS nivel,
       ISNULL(canal, N'(todos)') AS canal,
       COALESCE(CONVERT(NVARCHAR(7), anio), N'(todos)') AS anio,
       tiendas, pedidos,
       CONVERT(DECIMAL(14,0), venta_usd) AS venta_usd_ene_nov,
       CONVERT(DECIMAL(10,0), venta_usd / NULLIF(pedidos, 0)) AS ticket_promedio_usd,
       CONVERT(DECIMAL(8,2), venta_usd / NULLIF(litros, 0))   AS usd_por_litro,
       CONVERT(DECIMAL(5,1), 100.0 * venta_usd
             / SUM(CASE WHEN nivel IN (2, 3) THEN venta_usd END) OVER (PARTITION BY anio)) AS participacion_en_su_anio_pct
FROM cubo
WHERE nivel <> 0 OR anio >= 2025          -- detalle canal × año solo de los dos últimos años; todos los totales
ORDER BY CASE WHEN nivel IN (2, 3) THEN 1 ELSE 0 END, canal, anio;

/* ---------------------------------------------------------------------
   Resultado (enero-noviembre, 2021-2026)
   Interpretación: las licorerías y tabaquerías concentran el 41,8 % de la venta (28 tiendas),
   los supermercados el 28,6 % (11 tiendas, bajando a 26,4 % en 2026) y los hipermercados y
   clubes el 14,8 % con solo 5 tiendas y el mayor ticket (USD 9 514 por pedido). Conveniencia y
   combustible tiene 53 tiendas, el 9,2 % de la venta y el ticket más bajo (USD 1 565), y sube a
   10,4 % en 2026 con 45 tiendas activas. En el total, el ticket promedio cae de USD 5 191 (2021)
   a USD 3 898 (2026) mientras los pedidos suben de 4 332 a 5 770 y las tiendas activas de 79 a
   97: hay más pedidos y más pequeños. El precio medio por litro sube de 18,05 a 19,55 USD.
   Recomendación (D2): servicio diferenciado por canal: ventanas fijas de entrega con camión
   completo para hipermercados y grandes licorerías; rutas agrupadas y días de entrega
   consolidados para conveniencia, donde el ticket pequeño encarece cada entrega.
   --------------------------------------------------------------------- */

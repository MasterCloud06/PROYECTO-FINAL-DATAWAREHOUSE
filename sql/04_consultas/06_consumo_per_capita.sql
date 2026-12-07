/* =====================================================================
   ÁMBAR · INF432 · 04_consultas/06_consumo_per_capita.sql
   C6 · Litros y venta por habitante del condado de Johnson
        (integra ventas del Estado y población del Censo; LAG, SUM OVER)
   Decisión: D3 · Qué familias priorizar: separa el crecimiento que viene de
             más habitantes del que viene de más litros por persona
             (jefe de categorías, anual al planificar el surtido).
   Pregunta: ¿Los litros vendidos por habitante crecen o caen, y cuánto de la
             variación de la venta explica el crecimiento de la población?
   Técnica:  une fact_ventas (por año) con fact_poblacion_condado (población
             al 1 de julio de ese año) a través de dim_fecha y dim_condado;
             LAG() da las variaciones interanuales y SUM() OVER el acumulado.
             Años completos con estimación del Censo: 2021 a 2025.
   KPI:      litros por habitante = litros del año / población estimada del año.
             Son ventas del Estado a las tiendas con licencia, no compras de los
             consumidores: el indicador aproxima el consumo, pero no lo mide.
   ===================================================================== */
USE DW_AMBAR;
SET NOCOUNT ON;

WITH ventas AS (
    SELECT d.anio, SUM(f.litros) AS litros, SUM(f.venta_usd) AS venta_usd
    FROM gold.fact_ventas f
    JOIN gold.dim_fecha d ON d.fecha_key = f.fecha_key
    GROUP BY d.anio
),
poblacion AS (
    SELECT d.anio, p.poblacion
    FROM gold.fact_poblacion_condado p
    JOIN gold.dim_condado c ON c.condado_key = p.condado_key
    JOIN gold.dim_fecha d   ON d.fecha_key = p.fecha_key
    WHERE c.condado_fips = '19103'
),
anual AS (
    SELECT v.anio, p.poblacion, v.litros, v.venta_usd,
           v.litros / p.poblacion    AS litros_por_habitante,
           v.venta_usd / p.poblacion AS usd_por_habitante
    FROM ventas v JOIN poblacion p ON p.anio = v.anio
)
SELECT anio, poblacion,
       CONVERT(DECIMAL(12,0), litros)              AS litros,
       CONVERT(DECIMAL(8,2), litros_por_habitante) AS litros_por_habitante,
       CONVERT(DECIMAL(8,2), usd_por_habitante)    AS usd_por_habitante,
       CONVERT(DECIMAL(6,2), 100.0 * (poblacion * 1.0 / LAG(poblacion) OVER (ORDER BY anio) - 1))      AS var_poblacion_pct,
       CONVERT(DECIMAL(6,2), 100.0 * (litros / LAG(litros) OVER (ORDER BY anio) - 1))                   AS var_litros_pct,
       CONVERT(DECIMAL(6,2), 100.0 * (litros_por_habitante / LAG(litros_por_habitante) OVER (ORDER BY anio) - 1)) AS var_litros_por_hab_pct,
       CONVERT(DECIMAL(14,0), SUM(litros) OVER (ORDER BY anio ROWS UNBOUNDED PRECEDING)) AS litros_acumulados
FROM anual
ORDER BY anio;

/* ---------------------------------------------------------------------
   Resultado (años completos 2021-2025)
   Interpretación: el condado creció de 155 142 a 160 044 habitantes (+3,2 %), pero los litros
   despachados bajaron 8,6 % y los litros por habitante pasaron de 8,77 a 7,77 (−11,4 %);
   la venta por habitante bajó de USD 159,44 a USD 150,53. La caída de volumen viene de menos
   litros por persona y no de la población, que la compensa en parte (~0,7 % por año).
   Recomendación (D3): no apoyar el plan de crecimiento en volumen; priorizar valor (mezcla de
   mayor precio por litro) y las familias que crecen; actualizar el indicador cada año cuando
   el Censo publique la nueva estimación.
   --------------------------------------------------------------------- */

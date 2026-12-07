/* =====================================================================
   ÁMBAR · INF432 · 04_consultas/03_tendencia_semanal_medias_moviles.sql
   C3 · Tendencia semanal de litros: medias móviles, variación interanual
        y efecto de los feriados (AVG OVER, LAG, LEAD, ROLLUP)
   Decisión: D1 · Cuántos litros preparar y despachar cada semana
             (jefe de logística, semanal).
   Pregunta: ¿La demanda semanal sube o baja frente al año anterior y qué
             pasa en las semanas con feriado y en la semana siguiente?
   Técnica:  AVG() OVER con marcos de 4 y 13 semanas suaviza la serie; LAG(52)
             trae la misma semana del año anterior; LEAD(1) trae la semana
             siguiente; GROUP BY ROLLUP resume el efecto de los feriados.
   KPI:      litros semanales y variación interanual = litros / litros de la
             misma semana del año anterior − 1.
   ===================================================================== */
USE DW_AMBAR;
SET NOCOUNT ON;

IF OBJECT_ID('tempdb..#sem') IS NOT NULL DROP TABLE #sem;
SELECT s.semana, s.litros, s.dias_habiles, s.feriados, s.feriado,
       AVG(s.litros) OVER (ORDER BY s.semana ROWS BETWEEN 3 PRECEDING AND CURRENT ROW)  AS media_movil_4s,
       AVG(s.litros) OVER (ORDER BY s.semana ROWS BETWEEN 12 PRECEDING AND CURRENT ROW) AS media_movil_13s,
       AVG(s.litros) OVER (ORDER BY s.semana ROWS BETWEEN 6 PRECEDING AND 6 FOLLOWING)  AS media_centrada_13s,
       LAG(s.litros, 52) OVER (ORDER BY s.semana)                                       AS litros_hace_52s,
       LEAD(s.litros, 1) OVER (ORDER BY s.semana)                                       AS litros_semana_siguiente,
       LAG(s.feriados, 1) OVER (ORDER BY s.semana)                                      AS feriados_semana_anterior
INTO #sem
FROM gold.vw_serie_semanal_litros s;

/* Resultado 1: últimas 13 semanas con medias móviles y variación interanual */
SELECT TOP (13) semana, CONVERT(DECIMAL(10,0), litros) AS litros,
       CONVERT(DECIMAL(10,0), media_movil_4s)  AS media_movil_4s,
       CONVERT(DECIMAL(10,0), media_movil_13s) AS media_movil_13s,
       CONVERT(DECIMAL(10,0), litros_hace_52s) AS litros_hace_52s,
       CONVERT(DECIMAL(6,1), 100.0 * (litros / NULLIF(litros_hace_52s, 0) - 1)) AS variacion_interanual_pct,
       feriado
FROM #sem
ORDER BY semana DESC;

/* Resultado 2: índice de cada tipo de semana frente a su media centrada de 13 semanas (100 = normal) */
SELECT ISNULL(tipo_semana, N'Todas') AS tipo_semana,
       COUNT(*) AS semanas,
       CONVERT(DECIMAL(6,1), AVG(100.0 * litros / media_centrada_13s))                  AS indice_semana,
       CONVERT(DECIMAL(6,1), AVG(100.0 * litros_semana_siguiente / media_centrada_13s)) AS indice_semana_siguiente
FROM (
    SELECT *, CASE WHEN feriados > 0 THEN N'Con feriado'
                   WHEN feriados_semana_anterior > 0 THEN N'Después de un feriado'
                   ELSE N'Normal' END AS tipo_semana
    FROM #sem
    WHERE litros_semana_siguiente IS NOT NULL
) x
GROUP BY ROLLUP (tipo_semana)
ORDER BY GROUPING(tipo_semana), tipo_semana;

/* Resultado 3: media semanal por año en la misma ventana del calendario (semanas que empiezan
   hasta el mismo día del año que la última semana cargada), para comparar años completos con 2026 */
DECLARE @dia_tope INT = (SELECT DATEPART(DAYOFYEAR, MAX(semana)) FROM #sem);
SELECT YEAR(semana) AS anio, COUNT(*) AS semanas,
       CONVERT(DECIMAL(10,0), AVG(litros)) AS litros_promedio_semana,
       CONVERT(DECIMAL(6,1), 100.0 * (AVG(litros) / LAG(AVG(litros)) OVER (ORDER BY YEAR(semana)) - 1)) AS variacion_pct
FROM #sem
WHERE DATEPART(DAYOFYEAR, semana) <= @dia_tope
GROUP BY YEAR(semana)
ORDER BY anio;

/* Resultado 4: estacionalidad. Índice de cada semana ISO frente al promedio de su año
   (100 = semana promedio), años completos 2021-2025; las 5 semanas más altas */
WITH s AS (
    SELECT semana, litros, AVG(litros) OVER (PARTITION BY YEAR(semana)) AS promedio_anio
    FROM #sem WHERE YEAR(semana) BETWEEN 2021 AND 2025
)
SELECT TOP (5) DATEPART(ISO_WEEK, semana) AS semana_iso, COUNT(*) AS anios,
       CONVERT(DECIMAL(6,1), AVG(100.0 * litros / promedio_anio)) AS indice_estacional,
       MIN(semana) AS primera_vez
FROM s
GROUP BY DATEPART(ISO_WEEK, semana)
ORDER BY indice_estacional DESC;

/* ---------------------------------------------------------------------
   Resultado (serie de 308 semanas, 2021-01-04 a 2026-11-23)
   Interpretación: la media móvil de 13 semanas cerró noviembre de 2026 en unos 27 000 litros
   por semana; la semana de Acción de Gracias (2026-11-23) despachó 20 701 litros, igual que un
   año antes (−0,3 %). Las semanas con feriado no caen (índice 101 frente a su media centrada),
   pero la semana siguiente a un feriado cae a un índice de 90,5: unos 9,5 puntos menos de lo normal.
   En la misma ventana del calendario, la semana promedio bajó de 26 323 litros en 2021 a
   24 249 en 2026, con un repunte de +1,7 % frente a 2025. La semana ISO 35 (fines de agosto)
   es la de mayor despacho (índice 144 en 2021-2025), seguida de la 14 (fin de marzo, 141) y
   la 45 (inicio de noviembre, 133).
   Recomendación (D1): planificar personal y camiones sobre la media móvil de 13 semanas y
   el pronóstico de los notebooks; reducir cerca de 10 % la capacidad la semana posterior a
   cada feriado y reforzarla a fines de agosto.
   --------------------------------------------------------------------- */

/* =====================================================================
   ÁMBAR · INF432 · 03_gold/02_usp_dim_fecha.sql
   Dimensión de fechas GENERADA (no proviene de ninguna fuente).
   Feriados: días de descanso pagado del Estado de Iowa, Iowa Code §1C.2
   (el almacén estatal no despacha esos días). Si caen en sábado se
   observan el viernes anterior y si caen en domingo, el lunes siguiente.
   Re-ejecutable: MERGE por fecha_key.
   ===================================================================== */
USE DW_AMBAR;
GO

CREATE OR ALTER FUNCTION gold.fn_feriados_iowa (@anio INT)
RETURNS TABLE
AS
RETURN
WITH base AS (
    SELECT DATEFROMPARTS(@anio, 1, 1) AS d1, DATEFROMPARTS(@anio, 5, 31) AS fin_mayo,
           DATEFROMPARTS(@anio, 9, 1) AS d_sep, DATEFROMPARTS(@anio, 11, 1) AS d_nov,
           DATEFROMPARTS(@anio, 1, 1) AS d_ene
),
-- n-ésimo día de la semana: (DATEDIFF desde un lunes conocido) % 7 = 0 para lunes
calc AS (
    SELECT
        DATEFROMPARTS(@anio, 1, 1)  AS anio_nuevo,
        -- tercer lunes de enero
        DATEADD(DAY, 14 + (7 - DATEDIFF(DAY, '19000101', d_ene) % 7) % 7, d_ene) AS mlk,
        -- último lunes de mayo
        DATEADD(DAY, -(DATEDIFF(DAY, '19000101', fin_mayo) % 7), fin_mayo) AS memorial,
        DATEFROMPARTS(@anio, 7, 4)  AS independencia,
        -- primer lunes de septiembre
        DATEADD(DAY, (7 - DATEDIFF(DAY, '19000101', d_sep) % 7) % 7, d_sep) AS trabajo,
        DATEFROMPARTS(@anio, 11, 11) AS veteranos,
        -- cuarto jueves de noviembre (jueves: DATEDIFF % 7 = 3)
        DATEADD(DAY, 21 + (10 - DATEDIFF(DAY, '19000101', d_nov) % 7) % 7, d_nov) AS accion_gracias,
        DATEFROMPARTS(@anio, 12, 25) AS navidad
    FROM base
),
lista AS (
    SELECT v.fecha, v.nombre, v.trasladable
    FROM calc
    CROSS APPLY (VALUES
        (anio_nuevo,                    N'Año Nuevo', 1),
        (mlk,                           N'Día de Martin Luther King Jr.', 0),
        (memorial,                      N'Memorial Day', 0),
        (independencia,                 N'Día de la Independencia', 1),
        (trabajo,                       N'Labor Day', 0),
        (veteranos,                     N'Día de los Veteranos', 1),
        (accion_gracias,                N'Día de Acción de Gracias', 0),
        (DATEADD(DAY, 1, accion_gracias), N'Viernes posterior a Acción de Gracias', 0),
        (navidad,                       N'Navidad', 1)
    ) AS v(fecha, nombre, trasladable)
)
SELECT CASE WHEN trasladable = 1 AND DATEDIFF(DAY, '19000101', fecha) % 7 = 5 THEN DATEADD(DAY, -1, fecha) -- sábado -> viernes
            WHEN trasladable = 1 AND DATEDIFF(DAY, '19000101', fecha) % 7 = 6 THEN DATEADD(DAY,  1, fecha) -- domingo -> lunes
            ELSE fecha END AS fecha_observada,
       fecha AS fecha_oficial,
       nombre
FROM lista;
GO

CREATE OR ALTER PROCEDURE gold.usp_generar_dim_fecha
    @desde DATE = '2020-01-01',
    @hasta DATE = '2027-12-31',
    @lote_id INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET DATEFIRST 1;   -- lunes = 1 (ISO)
    DECLARE @inicio DATETIME2(3) = SYSDATETIME(), @ins INT, @upd INT;

    ;WITH n AS (
        SELECT TOP (DATEDIFF(DAY, @desde, @hasta) + 1)
               ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS i
        FROM sys.all_objects a CROSS JOIN sys.all_objects b
    ),
    d AS (SELECT DATEADD(DAY, i, @desde) AS fecha FROM n),
    fer AS (
        SELECT f.fecha_observada, MIN(f.nombre) AS nombre
        FROM (SELECT DISTINCT YEAR(fecha) AS anio FROM d) y
        CROSS APPLY gold.fn_feriados_iowa(y.anio) f
        GROUP BY f.fecha_observada
    ),
    src AS (
        SELECT
            CONVERT(INT, CONVERT(CHAR(8), d.fecha, 112))                 AS fecha_key,
            d.fecha,
            YEAR(d.fecha)                                                AS anio,
            CONVERT(TINYINT, (MONTH(d.fecha) + 5) / 6)                   AS semestre,
            CONVERT(TINYINT, DATEPART(QUARTER, d.fecha))                 AS trimestre,
            CONVERT(TINYINT, MONTH(d.fecha))                             AS mes,
            CHOOSE(MONTH(d.fecha), N'Enero', N'Febrero', N'Marzo', N'Abril', N'Mayo', N'Junio', N'Julio',
                   N'Agosto', N'Septiembre', N'Octubre', N'Noviembre', N'Diciembre') AS nombre_mes,
            CHOOSE(MONTH(d.fecha), N'Ene', N'Feb', N'Mar', N'Abr', N'May', N'Jun', N'Jul',
                   N'Ago', N'Sep', N'Oct', N'Nov', N'Dic')               AS mes_abrev,
            CONVERT(CHAR(7), d.fecha, 120)                               AS anio_mes,
            CONCAT(YEAR(d.fecha), '-T', DATEPART(QUARTER, d.fecha))      AS anio_trimestre,
            CONVERT(TINYINT, DAY(d.fecha))                               AS dia,
            CONVERT(TINYINT, DATEPART(WEEKDAY, d.fecha))                 AS dia_semana,
            CHOOSE(DATEPART(WEEKDAY, d.fecha), N'Lunes', N'Martes', N'Miércoles', N'Jueves',
                   N'Viernes', N'Sábado', N'Domingo')                    AS nombre_dia,
            CONVERT(BIT, CASE WHEN DATEPART(WEEKDAY, d.fecha) >= 6 THEN 1 ELSE 0 END) AS es_fin_semana,
            CONVERT(TINYINT, DATEPART(ISO_WEEK, d.fecha))                AS semana_iso,
            -- año ISO: el del jueves de esa semana
            YEAR(DATEADD(DAY, 4 - DATEPART(WEEKDAY, d.fecha), d.fecha))  AS anio_iso,
            DATEADD(DAY, 1 - DATEPART(WEEKDAY, d.fecha), d.fecha)        AS inicio_semana,
            DATEFROMPARTS(YEAR(d.fecha), MONTH(d.fecha), 1)              AS inicio_mes,
            CONVERT(SMALLINT, DATEPART(DAYOFYEAR, d.fecha))              AS dia_del_anio,
            CONVERT(BIT, CASE WHEN fer.fecha_observada IS NULL THEN 0 ELSE 1 END) AS es_feriado,
            fer.nombre                                                   AS nombre_feriado,
            CONVERT(BIT, CASE WHEN DATEPART(WEEKDAY, d.fecha) <= 5 AND fer.fecha_observada IS NULL
                              THEN 1 ELSE 0 END)                         AS es_dia_habil
        FROM d LEFT JOIN fer ON fer.fecha_observada = d.fecha
        UNION ALL   -- miembro desconocido
        SELECT -1, '19000101', 1900, 1, 1, 1, N'Desconocido', N'N/D', '1900-01', '1900-T1', 1, 1,
               N'Desconocido', 0, 1, 1900, '19000101', '19000101', 1, 0, NULL, 0
    )
    MERGE gold.dim_fecha AS t
    USING src AS s ON t.fecha_key = s.fecha_key
    WHEN MATCHED AND (t.es_feriado <> s.es_feriado OR ISNULL(t.nombre_feriado, N'') <> ISNULL(s.nombre_feriado, N'')
                      OR t.es_dia_habil <> s.es_dia_habil) THEN
        UPDATE SET es_feriado = s.es_feriado, nombre_feriado = s.nombre_feriado, es_dia_habil = s.es_dia_habil
    WHEN NOT MATCHED THEN
        INSERT (fecha_key, fecha, anio, semestre, trimestre, mes, nombre_mes, mes_abrev, anio_mes, anio_trimestre,
                dia, dia_semana, nombre_dia, es_fin_semana, semana_iso, anio_iso, inicio_semana, inicio_mes,
                dia_del_anio, es_feriado, nombre_feriado, es_dia_habil)
        VALUES (s.fecha_key, s.fecha, s.anio, s.semestre, s.trimestre, s.mes, s.nombre_mes, s.mes_abrev, s.anio_mes,
                s.anio_trimestre, s.dia, s.dia_semana, s.nombre_dia, s.es_fin_semana, s.semana_iso, s.anio_iso,
                s.inicio_semana, s.inicio_mes, s.dia_del_anio, s.es_feriado, s.nombre_feriado, s.es_dia_habil);

    SELECT @ins = COUNT(*) FROM gold.dim_fecha;
    IF @lote_id IS NOT NULL
        EXEC control.usp_registrar_paso @lote_id, 'ORO', N'gold.usp_generar_dim_fecha', N'gold.dim_fecha', @inicio,
             @filas_leidas = @ins, @filas_insertadas = NULL;
END;
GO

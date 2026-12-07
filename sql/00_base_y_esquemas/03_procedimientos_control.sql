/* =====================================================================
   ÁMBAR · INF432 · 03_procedimientos_control.sql
   Procedimientos auxiliares del esquema control: parámetros, lotes,
   pasos, cifras de control, errores e inventario de archivos fuente.
   ===================================================================== */
USE DW_AMBAR;
GO

/* Fija la carpeta data/raw del repositorio (termina en '\'). */
CREATE OR ALTER PROCEDURE control.usp_configurar_ruta_datos
    @ruta NVARCHAR(400)
AS
BEGIN
    SET NOCOUNT ON;
    IF RIGHT(@ruta, 1) <> N'\' SET @ruta += N'\';
    MERGE control.parametro AS t
    USING (SELECT 'RUTA_DATOS' AS nombre, @ruta AS valor) AS s
       ON t.nombre = s.nombre
    WHEN MATCHED THEN UPDATE SET valor = s.valor, actualizado = SYSDATETIME()
    WHEN NOT MATCHED THEN INSERT (nombre, valor, descripcion)
         VALUES (s.nombre, s.valor, N'Carpeta data\raw del repositorio (la lee el servicio de SQL Server)');
END;
GO

CREATE OR ALTER FUNCTION control.fn_parametro (@nombre VARCHAR(50))
RETURNS NVARCHAR(400)
AS
BEGIN
    RETURN (SELECT valor FROM control.parametro WHERE nombre = @nombre);
END;
GO

CREATE OR ALTER PROCEDURE control.usp_iniciar_lote
    @tipo    VARCHAR(20),
    @lote_id INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO control.lote_carga (tipo) VALUES (@tipo);
    SET @lote_id = SCOPE_IDENTITY();
END;
GO

CREATE OR ALTER PROCEDURE control.usp_finalizar_lote
    @lote_id INT,
    @estado  VARCHAR(12),
    @mensaje NVARCHAR(4000) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE control.lote_carga
       SET estado = @estado, fin = SYSDATETIME(), mensaje = @mensaje
     WHERE lote_id = @lote_id;
END;
GO

CREATE OR ALTER PROCEDURE control.usp_registrar_paso
    @lote_id            INT,
    @capa               VARCHAR(10),
    @procedimiento      NVARCHAR(128),
    @objeto_destino     NVARCHAR(128),
    @inicio             DATETIME2(3),
    @filas_leidas       BIGINT = NULL,
    @filas_insertadas   BIGINT = NULL,
    @filas_actualizadas BIGINT = NULL,
    @filas_sin_cambio   BIGINT = NULL,
    @filas_rechazadas   BIGINT = NULL,
    @monto_origen       DECIMAL(19,2) = NULL,
    @monto_destino      DECIMAL(19,2) = NULL,
    @estado             VARCHAR(12) = 'EXITOSO',
    @mensaje            NVARCHAR(4000) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO control.ejecucion_paso
        (lote_id, capa, procedimiento, objeto_destino, inicio, fin, filas_leidas, filas_insertadas,
         filas_actualizadas, filas_sin_cambio, filas_rechazadas, monto_origen, monto_destino, estado, mensaje)
    VALUES
        (@lote_id, @capa, @procedimiento, @objeto_destino, @inicio, SYSDATETIME(), @filas_leidas, @filas_insertadas,
         @filas_actualizadas, @filas_sin_cambio, @filas_rechazadas, @monto_origen, @monto_destino, @estado, @mensaje);
END;
GO

CREATE OR ALTER PROCEDURE control.usp_registrar_cifra
    @lote_id          INT,
    @tramo            VARCHAR(20),
    @entidad          NVARCHAR(60),
    @filas_origen     BIGINT,
    @filas_rechazadas BIGINT,
    @filas_destino    BIGINT,
    @suma_origen      DECIMAL(19,2) = NULL,
    @suma_rechazada   DECIMAL(19,2) = NULL,
    @suma_destino     DECIMAL(19,2) = NULL,
    @filas_filtradas  BIGINT = 0
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO control.cifra_control
        (lote_id, tramo, entidad, filas_origen, filas_rechazadas, filas_filtradas, filas_destino,
         suma_origen, suma_rechazada, suma_destino)
    VALUES
        (@lote_id, @tramo, @entidad, @filas_origen, @filas_rechazadas, @filas_filtradas, @filas_destino,
         @suma_origen, @suma_rechazada, @suma_destino);
END;
GO

CREATE OR ALTER PROCEDURE control.usp_registrar_error
    @lote_id INT = NULL
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO control.error_carga (lote_id, procedimiento, numero, severidad, linea, mensaje)
    VALUES (@lote_id, ERROR_PROCEDURE(), ERROR_NUMBER(), ERROR_SEVERITY(), ERROR_LINE(), ERROR_MESSAGE());
END;
GO

/* Lee data/raw/manifiesto_fuentes.csv (lo genera data/descargar_fuentes.py) y
   actualiza control.archivo_fuente: ruta, filas esperadas y SHA-256 de cada archivo. */
CREATE OR ALTER PROCEDURE control.usp_registrar_manifiesto
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @ruta NVARCHAR(400) = control.fn_parametro('RUTA_DATOS');
    IF @ruta IS NULL
        THROW 50001, N'Falta el parámetro RUTA_DATOS: ejecute control.usp_configurar_ruta_datos.', 1;

    CREATE TABLE #manifiesto (archivo NVARCHAR(260), bytes BIGINT, filas BIGINT, sha256 CHAR(64),
                              fecha_extraccion DATE, monto_total DECIMAL(19,2) NULL);
    DECLARE @sql NVARCHAR(MAX) = N'BULK INSERT #manifiesto FROM ''' + REPLACE(@ruta, '''', '''''')
        + N'manifiesto_fuentes.csv'' WITH (FORMAT = ''CSV'', FIRSTROW = 2, CODEPAGE = ''65001'', ROWTERMINATOR = ''0x0a'');';
    EXEC sys.sp_executesql @sql;

    MERGE control.archivo_fuente AS t
    USING (
        SELECT archivo AS ruta_relativa,
               CASE LEFT(archivo, CHARINDEX('/', archivo) - 1)
                    WHEN 'ventas' THEN 'VENTAS' WHEN 'productos' THEN 'PRODUCTOS'
                    WHEN 'tiendas' THEN 'TIENDAS' WHEN 'censo' THEN 'CENSO' END AS fuente,
               CASE WHEN archivo LIKE '%.jsonl' THEN 'JSONL' ELSE 'CSV' END AS formato,
               CASE WHEN archivo LIKE 'censo/%' THEN '1252' ELSE '65001' END AS codepage,
               filas, sha256, fecha_extraccion, monto_total
        FROM #manifiesto
    ) AS s
       ON t.ruta_relativa = s.ruta_relativa
    WHEN MATCHED THEN UPDATE SET filas_esperadas = s.filas, sha256 = s.sha256, monto_esperado = s.monto_total,
                                 fecha_extraccion = s.fecha_extraccion, activo = 1
    WHEN NOT MATCHED THEN INSERT (fuente, ruta_relativa, formato, codepage, filas_esperadas, monto_esperado, sha256, fecha_extraccion)
         VALUES (s.fuente, s.ruta_relativa, s.formato, s.codepage, s.filas, s.monto_total, s.sha256, s.fecha_extraccion)
    WHEN NOT MATCHED BY SOURCE THEN UPDATE SET activo = 0;   -- archivo retirado del manifiesto
END;
GO
PRINT N'Procedimientos de control listos.';
GO

/* =====================================================================
   ÁMBAR · INF432 · 01_bronze/02_usp_bronze.sql
   Procedimientos de carga de la capa Bronce: uno por fuente y uno que
   los orquesta. Cada fuente se recarga completa (TRUNCATE + BULK INSERT)
   dentro de una transacción: si un archivo falla, Bronce conserva la
   carga anterior. Por eso ejecutar dos veces no duplica filas.

   Integridad por archivo (cifra FUENTE -> BRONCE):
     - SHA-256 del archivo leído = SHA-256 del manifiesto;
     - filas cargadas = filas del manifiesto;
     - suma de sales_dollars cargada = monto del manifiesto (ventas).
   ===================================================================== */
USE DW_AMBAR;
GO

/* ---------------------------------------------------------------------
   Utilidad: carga un archivo en la vista BULK de su tabla Bronce.
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE bronze.usp_bulk_archivo
    @lote_id    INT,
    @archivo_id INT,
    @vista      NVARCHAR(256),
    @filas      BIGINT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @ruta_base NVARCHAR(400) = control.fn_parametro('RUTA_DATOS'),
            @ruta NVARCHAR(700), @formato VARCHAR(10), @codepage VARCHAR(10),
            @sha_esperado CHAR(64), @sha_leido CHAR(64), @fext DATE, @sql NVARCHAR(MAX);

    SELECT @ruta = @ruta_base + REPLACE(ruta_relativa, '/', '\'), @formato = formato,
           @codepage = codepage, @sha_esperado = sha256, @fext = fecha_extraccion
    FROM control.archivo_fuente WHERE archivo_id = @archivo_id;

    -- 1) Integridad: el archivo es exactamente el del manifiesto.
    SET @sql = N'SELECT @h = CONVERT(CHAR(64), HASHBYTES(''SHA2_256'', BulkColumn), 2)
                 FROM OPENROWSET(BULK ''' + REPLACE(@ruta, '''', '''''') + N''', SINGLE_BLOB) AS b;';
    EXEC sys.sp_executesql @sql, N'@h CHAR(64) OUTPUT', @h = @sha_leido OUTPUT;
    IF @sha_esperado IS NOT NULL AND LOWER(@sha_leido) <> LOWER(@sha_esperado)
    BEGIN
        DECLARE @msg NVARCHAR(2048) = N'SHA-256 distinto al manifiesto en ' + @ruta;
        THROW 50010, @msg, 1;
    END;

    -- 2) Metadatos que completan los DEFAULT de la tabla Bronce.
    EXEC sys.sp_set_session_context @key = N'lote_id',          @value = @lote_id;
    EXEC sys.sp_set_session_context @key = N'archivo_id',       @value = @archivo_id;
    EXEC sys.sp_set_session_context @key = N'fecha_extraccion', @value = @fext;

    -- 3) BULK INSERT sin transformar valores.
    SET @sql = N'BULK INSERT ' + @vista + N' FROM ''' + REPLACE(@ruta, '''', '''''') + N''' WITH ('
        + CASE WHEN @formato = 'CSV'
               THEN N'FORMAT = ''CSV'', FIELDQUOTE = ''"'', FIRSTROW = 2, '
               ELSE N'FIELDTERMINATOR = ''0x1f'', '         -- JSONL: una línea = un documento
          END
        + N'CODEPAGE = ''' + @codepage + N''', ROWTERMINATOR = ''0x0a'', TABLOCK);';
    EXEC sys.sp_executesql @sql;
    SET @filas = @@ROWCOUNT;
END;
GO

/* ---------------------------------------------------------------------
   Plantilla común para cada fuente: recarga completa transaccional.
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE bronze.usp_cargar_fuente
    @lote_id INT,
    @fuente  VARCHAR(30),
    @tabla   NVARCHAR(256),
    @vista   NVARCHAR(256)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @inicio DATETIME2(3) = SYSDATETIME(), @archivo_id INT, @filas BIGINT,
            @esperadas BIGINT, @total BIGINT = 0, @total_esperado BIGINT = 0,
            @monto_esperado DECIMAL(19,2), @monto_cargado DECIMAL(19,2), @sql NVARCHAR(MAX),
            @monto_total_esperado DECIMAL(19,2), @monto_total_cargado DECIMAL(19,2),
            @proc NVARCHAR(128) = N'bronze.usp_cargar_fuente(' + @fuente + N')';

    BEGIN TRY
        IF NOT EXISTS (SELECT 1 FROM control.archivo_fuente WHERE fuente = @fuente AND activo = 1)
        BEGIN
            DECLARE @m NVARCHAR(200) = N'No hay archivos activos para la fuente ' + @fuente;
            THROW 50011, @m, 1;
        END;

        BEGIN TRANSACTION;
        SET @sql = N'TRUNCATE TABLE ' + @tabla + N';';
        EXEC sys.sp_executesql @sql;

        DECLARE c CURSOR LOCAL FAST_FORWARD FOR
            SELECT archivo_id, filas_esperadas, monto_esperado
            FROM control.archivo_fuente WHERE fuente = @fuente AND activo = 1 ORDER BY ruta_relativa;
        OPEN c;
        FETCH NEXT FROM c INTO @archivo_id, @esperadas, @monto_esperado;
        WHILE @@FETCH_STATUS = 0
        BEGIN
            EXEC bronze.usp_bulk_archivo @lote_id, @archivo_id, @vista, @filas OUTPUT;

            SET @monto_cargado = NULL;
            IF @fuente = 'VENTAS'
                SELECT @monto_cargado = SUM(TRY_CONVERT(DECIMAL(19,2), sales_dollars))
                FROM bronze.iowa_ventas WHERE archivo_id = @archivo_id;

            DECLARE @entidad NVARCHAR(60) = (SELECT RIGHT(ruta_relativa, 60) FROM control.archivo_fuente WHERE archivo_id = @archivo_id);
            EXEC control.usp_registrar_cifra @lote_id, 'FUENTE->BRONCE', @entidad,
                 @filas_origen = @esperadas, @filas_rechazadas = 0, @filas_destino = @filas,
                 @suma_origen = @monto_esperado, @suma_rechazada = 0, @suma_destino = @monto_cargado;

            IF @esperadas IS NOT NULL AND @esperadas <> @filas
            BEGIN
                DECLARE @m2 NVARCHAR(400) = CONCAT(N'Filas cargadas (', @filas, N') distintas a las del manifiesto (', @esperadas, N') en ', @entidad);
                THROW 50012, @m2, 1;
            END;
            IF @monto_esperado IS NOT NULL AND ISNULL(@monto_cargado, 0) <> @monto_esperado
            BEGIN
                DECLARE @m3 NVARCHAR(400) = CONCAT(N'Monto cargado (', @monto_cargado, N') distinto al del manifiesto (', @monto_esperado, N') en ', @entidad);
                THROW 50013, @m3, 1;
            END;
            SET @total += @filas;
            SET @total_esperado += ISNULL(@esperadas, @filas);
            IF @monto_esperado IS NOT NULL
                SELECT @monto_total_esperado = ISNULL(@monto_total_esperado, 0) + @monto_esperado,
                       @monto_total_cargado  = ISNULL(@monto_total_cargado, 0) + @monto_cargado;
            FETCH NEXT FROM c INTO @archivo_id, @esperadas, @monto_esperado;
        END;
        CLOSE c; DEALLOCATE c;
        COMMIT TRANSACTION;

        EXEC control.usp_registrar_paso @lote_id, 'BRONCE', @proc, @tabla, @inicio,
             @filas_leidas = @total_esperado, @filas_insertadas = @total, @filas_rechazadas = 0,
             @monto_origen = @monto_total_esperado, @monto_destino = @monto_total_cargado;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC control.usp_registrar_error @lote_id;
        DECLARE @err NVARCHAR(4000) = ERROR_MESSAGE();
        EXEC control.usp_registrar_paso @lote_id, 'BRONCE', @proc, @tabla, @inicio, @estado = 'FALLIDO', @mensaje = @err;
        THROW;
    END CATCH;
END;
GO

/* ---------- Un procedimiento por fuente (lo exige R2) ---------- */
CREATE OR ALTER PROCEDURE bronze.usp_cargar_ventas    @lote_id INT AS
    EXEC bronze.usp_cargar_fuente @lote_id, 'VENTAS',    N'bronze.iowa_ventas',         N'bronze.vw_bulk_iowa_ventas';
GO
CREATE OR ALTER PROCEDURE bronze.usp_cargar_productos @lote_id INT AS
    EXEC bronze.usp_cargar_fuente @lote_id, 'PRODUCTOS', N'bronze.iowa_productos_json', N'bronze.vw_bulk_iowa_productos_json';
GO
CREATE OR ALTER PROCEDURE bronze.usp_cargar_tiendas   @lote_id INT AS
    EXEC bronze.usp_cargar_fuente @lote_id, 'TIENDAS',   N'bronze.iowa_tiendas',        N'bronze.vw_bulk_iowa_tiendas';
GO
CREATE OR ALTER PROCEDURE bronze.usp_cargar_censo     @lote_id INT AS
    EXEC bronze.usp_cargar_fuente @lote_id, 'CENSO',     N'bronze.censo_poblacion',     N'bronze.vw_bulk_censo_poblacion';
GO

/* ---------- Orquestador de la capa Bronce ---------- */
CREATE OR ALTER PROCEDURE bronze.usp_cargar_bronce
    @lote_id INT
AS
BEGIN
    SET NOCOUNT ON;
    EXEC control.usp_registrar_manifiesto;   -- inventario y cifras esperadas de cada archivo
    EXEC bronze.usp_cargar_ventas    @lote_id;
    EXEC bronze.usp_cargar_productos @lote_id;
    EXEC bronze.usp_cargar_tiendas   @lote_id;
    EXEC bronze.usp_cargar_censo     @lote_id;
END;
GO
PRINT N'Procedimientos de Bronce listos.';
GO

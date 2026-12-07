/* =====================================================================
   ÁMBAR · INF432 · 00_base_y_esquemas/04_usp_carga_completa.sql
   Procedimiento maestro: un lote = Bronce → Plata → Oro completos.
   - Cada capa trabaja en su propia transacción y lanza error si sus
     cifras de control no cuadran.
   - Aquí se abre y cierra el lote, se impide que dos cargas corran a la
     vez, se verifica que todas las cifras del lote cuadren y que el
     importe de ventas sea el mismo de la fuente al Oro, y ante cualquier
     error el lote queda FALLIDO con su mensaje.
   - Re-ejecutable: Bronce y Plata se recargan completos y Oro aplica solo
     las diferencias (MERGE), así que repetir la carga no duplica nada.
   ejecutar_todo.sql lo crea al final, cuando ya existen los procedimientos
   de las tres capas.
   ===================================================================== */
USE DW_AMBAR;
GO

/* Cifras de control legibles por lote (evidencia de la bitácora ETL). */
CREATE OR ALTER VIEW control.vw_cifras_control
AS
SELECT c.lote_id, l.tipo AS tipo_lote, l.estado AS estado_lote, l.inicio AS inicio_lote,
       c.cifra_id, c.tramo, c.entidad,
       c.filas_origen, c.filas_rechazadas, c.filas_filtradas, c.filas_destino, c.diferencia_filas,
       c.suma_origen, c.suma_rechazada, c.suma_destino, c.diferencia_suma,
       CASE WHEN c.diferencia_filas = 0 AND c.diferencia_suma = 0 THEN N'CUADRA' ELSE N'NO CUADRA' END AS resultado
FROM control.cifra_control c
JOIN control.lote_carga l ON l.lote_id = c.lote_id;
GO

CREATE OR ALTER PROCEDURE control.usp_carga_completa
    @tipo    VARCHAR(20) = 'COMPLETA',
    @lote_id INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @inicio DATETIME2(3) = SYSDATETIME(), @msg NVARCHAR(4000), @rc INT;

    /* Una sola carga a la vez: el bloqueo es de la sesión y se libera al terminar. */
    EXEC @rc = sys.sp_getapplock @Resource = N'DW_AMBAR.carga_completa', @LockMode = 'Exclusive',
                                 @LockOwner = 'Session', @LockTimeout = 0;
    IF @rc < 0
        THROW 50090, N'Otra carga completa está en ejecución.', 1;

    /* Un lote que quedó EN_CURSO solo puede venir de una ejecución interrumpida. */
    UPDATE control.lote_carga
       SET estado = 'FALLIDO', fin = SYSDATETIME(), mensaje = N'Interrumpido: cerrado al iniciar el lote siguiente.'
     WHERE estado = 'EN_CURSO';

    EXEC control.usp_iniciar_lote @tipo, @lote_id OUTPUT;
    BEGIN TRY
        EXEC bronze.usp_cargar_bronce @lote_id;
        EXEC silver.usp_cargar_plata  @lote_id;
        EXEC gold.usp_cargar_oro      @lote_id;

        /* 1) Todas las cifras del lote cuadran y están los tres tramos. */
        IF EXISTS (SELECT 1 FROM control.cifra_control
                   WHERE lote_id = @lote_id AND (diferencia_filas <> 0 OR diferencia_suma <> 0))
            THROW 50091, N'Hay cifras de control del lote que no cuadran (ver control.vw_cifras_control).', 1;
        IF (SELECT COUNT(DISTINCT tramo) FROM control.cifra_control WHERE lote_id = @lote_id) < 3
            THROW 50092, N'Faltan cifras de control de algún tramo (FUENTE->BRONCE, BRONCE->PLATA, PLATA->ORO).', 1;

        /* 2) Importe de ventas de extremo a extremo, leído de las tablas y no solo de lo registrado. */
        DECLARE @filas_fuente BIGINT, @usd_fuente DECIMAL(19,2), @filas_rech BIGINT, @usd_rech DECIMAL(19,2),
                @filas_plata BIGINT, @usd_plata DECIMAL(19,2), @filas_oro BIGINT, @usd_oro DECIMAL(19,2), @usd_oro_mes DECIMAL(19,2);
        SELECT @filas_fuente = SUM(filas_esperadas), @usd_fuente = SUM(monto_esperado)
        FROM control.archivo_fuente WHERE activo = 1 AND fuente = 'VENTAS';
        SELECT @filas_rech = filas_rechazadas, @usd_rech = suma_rechazada
        FROM control.cifra_control
        WHERE lote_id = @lote_id AND tramo = 'BRONCE->PLATA' AND entidad = N'VENTAS (importe USD)';
        SELECT @filas_plata = COUNT_BIG(*), @usd_plata = SUM(venta_usd) FROM silver.ventas;
        SELECT @filas_oro = COUNT_BIG(*), @usd_oro = SUM(venta_usd) FROM gold.fact_ventas;
        SELECT @usd_oro_mes = SUM(venta_usd) FROM gold.fact_ventas_tienda_mes;

        IF EXISTS (SELECT 1
                   FROM (VALUES (@filas_fuente - @filas_rech, @filas_plata), (@filas_plata, @filas_oro),
                                (@usd_fuente - @usd_rech, @usd_plata), (@usd_plata, @usd_oro), (@usd_oro, @usd_oro_mes)) v (a, b)
                   WHERE a IS NULL OR b IS NULL OR a <> b)
        BEGIN
            SET @msg = CONCAT(N'El importe de ventas no cuadra entre capas. Fuente ', @filas_fuente, N' filas / ', @usd_fuente,
                              N' USD; rechazado ', @filas_rech, N' / ', @usd_rech, N'; Plata ', @filas_plata, N' / ', @usd_plata,
                              N'; Oro ', @filas_oro, N' / ', @usd_oro, N'; Oro mensual ', @usd_oro_mes, N' USD.');
            THROW 50093, @msg, 1;
        END;
        EXEC control.usp_registrar_cifra @lote_id, 'FUENTE->ORO', N'VENTAS de extremo a extremo (importe USD)',
             @filas_origen = @filas_fuente, @filas_rechazadas = @filas_rech, @filas_destino = @filas_oro,
             @suma_origen = @usd_fuente, @suma_rechazada = @usd_rech, @suma_destino = @usd_oro;

        SET @msg = CONCAT(N'Carga completa en ', DATEDIFF(SECOND, @inicio, SYSDATETIME()), N' s: ',
                          @filas_oro, N' líneas y ', @usd_oro, N' USD en gold.fact_ventas; ',
                          (SELECT COUNT(*) FROM control.cifra_control WHERE lote_id = @lote_id), N' cifras de control, todas cuadran.');
        EXEC control.usp_finalizar_lote @lote_id, 'EXITOSO', @msg;
        EXEC sys.sp_releaseapplock @Resource = N'DW_AMBAR.carga_completa', @LockOwner = 'Session';
        PRINT @msg;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        IF ERROR_PROCEDURE() LIKE N'%usp_carga_completa'   -- los procedimientos de cada capa ya registran sus propios errores
            EXEC control.usp_registrar_error @lote_id;
        SET @msg = ERROR_MESSAGE();
        EXEC control.usp_finalizar_lote @lote_id, 'FALLIDO', @msg;
        EXEC sys.sp_releaseapplock @Resource = N'DW_AMBAR.carga_completa', @LockOwner = 'Session';
        THROW;
    END CATCH;
END;
GO
PRINT N'Procedimiento maestro listo.';
GO

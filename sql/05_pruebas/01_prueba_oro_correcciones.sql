/* =====================================================================
   ÁMBAR · INF432 · 05_pruebas/01_prueba_oro_correcciones.sql
   Prueba de gold.usp_cargar_oro dentro de una transacción que se deshace
   al final: la base queda como estaba (solo avanzan los contadores IDENTITY).
     A. Repetición con las mismas entradas: Oro no inserta ni actualiza nada.
     B. Corrección histórica: Plata pasa a decir que una tienda, un producto
        y un proveedor con varias versiones siempre tuvieron el valor de su
        primera versión. Oro debe dejar una sola versión vigente de cada uno,
        re-apuntar a ella las ventas, la instantánea mensual y los resultados
        de minería, y borrar las versiones que ya no existen en la historia.
   Ejecutar desde la raíz del repositorio (-b: código de salida 1 si falla):
       sqlcmd -S .\SQLEXPRESS -E -b -d DW_AMBAR -i sql\05_pruebas\01_prueba_oro_correcciones.sql
   ===================================================================== */
SET NOCOUNT ON;
DECLARE @lote INT, @t INT, @p VARCHAR(20), @v INT, @k INT, @n BIGINT, @fallas NVARCHAR(2000) = N'',
        @riesgo_antes INT, @segm_antes INT, @error NVARCHAR(4000), @causa NVARCHAR(4000);
DECLARE @claves_t TABLE (k INT PRIMARY KEY);

BEGIN TRY
    BEGIN TRANSACTION;
    EXEC control.usp_iniciar_lote 'PRUEBA', @lote OUTPUT;

    /* ---------- A. Repetición con entradas idénticas ---------- */
    EXEC gold.usp_cargar_oro @lote;
    SELECT @n = SUM(ISNULL(filas_insertadas, 0) + ISNULL(filas_actualizadas, 0))
    FROM control.ejecucion_paso WHERE lote_id = @lote AND capa = 'ORO';
    IF @n <> 0 OR EXISTS (SELECT 1 FROM control.ejecucion_paso WHERE lote_id = @lote AND mensaje LIKE N'%eliminad%')
        SET @fallas += CONCAT(N'A: la repetición cambió ', @n, N' filas de Oro. ');
    PRINT CONCAT(N'A. Repetición con las mismas entradas: ', @n, N' filas de Oro insertadas o actualizadas.');

    /* ---------- B. Corrección histórica que fusiona versiones ---------- */
    -- la tienda y el producto con más versiones en que solo cambia el nombre o la descripción, y el proveedor con más versiones
    SELECT TOP (1) @t = tienda_id FROM gold.dim_tienda WHERE tienda_key <> -1 GROUP BY tienda_id
    HAVING COUNT(*) > 1 AND COUNT(DISTINCT direccion) = 1 AND COUNT(DISTINCT ciudad) = 1 AND COUNT(DISTINCT codigo_postal) = 1
    ORDER BY COUNT(*) DESC, tienda_id;
    SELECT TOP (1) @p = producto_id FROM gold.dim_producto WHERE producto_key <> -1 GROUP BY producto_id
    HAVING COUNT(*) > 1 AND COUNT(DISTINCT categoria_codigo) = 1 AND COUNT(DISTINCT proveedor_id) = 1
       AND COUNT(DISTINCT volumen_ml) = 1 AND COUNT(DISTINCT pack) = 1
    ORDER BY COUNT(*) DESC, producto_id;
    SELECT TOP (1) @v = proveedor_id FROM gold.dim_proveedor WHERE proveedor_key <> -1 GROUP BY proveedor_id
    HAVING COUNT(*) > 1 ORDER BY COUNT(*) DESC, proveedor_id;
    IF @t IS NULL OR @p IS NULL OR @v IS NULL
        THROW 50900, N'No hay tienda, producto o proveedor con varias versiones para la prueba.', 1;

    INSERT INTO @claves_t SELECT tienda_key FROM gold.dim_tienda WHERE tienda_id = @t;
    SELECT @riesgo_antes = COUNT(*) FROM gold.fact_riesgo_tienda WHERE tienda_key IN (SELECT k FROM @claves_t);
    SELECT @segm_antes   = COUNT(*) FROM gold.fact_segmento_tienda WHERE tienda_key IN (SELECT k FROM @claves_t);
    SET @error = CONCAT(N'B. Tienda ', @t, N' (', (SELECT COUNT(*) FROM @claves_t), N' versiones; ', @riesgo_antes, N' filas de riesgo y ',
                 @segm_antes, N' de segmento), producto ', @p, N' (', (SELECT COUNT(*) FROM gold.dim_producto WHERE producto_id = @p),
                 N' versiones) y proveedor ', @v, N' (', (SELECT COUNT(*) FROM gold.dim_proveedor WHERE proveedor_id = @v), N' versiones).');
    PRINT @error;

    -- la fuente corregida: todas sus líneas llevan el valor de la primera versión
    UPDATE s SET nombre_tienda = d.nombre_tienda
    FROM silver.ventas s JOIN gold.dim_tienda d ON d.tienda_id = s.tienda_id AND d.version = 1 WHERE s.tienda_id = @t;
    UPDATE s SET descripcion = d.descripcion
    FROM silver.ventas s JOIN gold.dim_producto d ON d.producto_id = s.producto_id AND d.version = 1 WHERE s.producto_id = @p;
    UPDATE s SET proveedor = d.proveedor
    FROM silver.ventas s JOIN gold.dim_proveedor d ON d.proveedor_id = s.proveedor_id AND d.version = 1 WHERE s.proveedor_id = @v;

    EXEC gold.usp_cargar_oro @lote;

    -- una sola versión, vigente y abierta
    IF (SELECT COUNT(*) FROM gold.dim_tienda WHERE tienda_id = @t) <> 1
       OR NOT EXISTS (SELECT 1 FROM gold.dim_tienda WHERE tienda_id = @t AND es_actual = 1 AND valido_hasta = '99991231')
        SET @fallas += N'B: la tienda no quedó con una sola versión vigente. ';
    IF (SELECT COUNT(*) FROM gold.dim_producto WHERE producto_id = @p) <> 1
       OR NOT EXISTS (SELECT 1 FROM gold.dim_producto WHERE producto_id = @p AND es_actual = 1 AND valido_hasta = '99991231')
        SET @fallas += N'B: el producto no quedó con una sola versión vigente. ';
    IF (SELECT COUNT(*) FROM gold.dim_proveedor WHERE proveedor_id = @v) <> 1
       OR NOT EXISTS (SELECT 1 FROM gold.dim_proveedor WHERE proveedor_id = @v AND es_actual = 1 AND valido_hasta = '99991231')
        SET @fallas += N'B: el proveedor no quedó con una sola versión vigente. ';

    -- todo lo que usaba las versiones viejas apunta ahora a la única versión
    SELECT @k = tienda_key FROM gold.dim_tienda WHERE tienda_id = @t AND es_actual = 1;
    IF EXISTS (SELECT 1 FROM silver.ventas s JOIN gold.fact_ventas f ON f.linea_id = s.linea_id WHERE s.tienda_id = @t AND f.tienda_key <> @k)
       OR EXISTS (SELECT 1 FROM gold.fact_ventas_tienda_mes WHERE tienda_id = @t AND tienda_key <> @k)
        SET @fallas += N'B: hay ventas de la tienda que no apuntan a su versión. ';
    IF (SELECT COUNT(*) FROM gold.fact_riesgo_tienda WHERE tienda_key = @k) <> @riesgo_antes
       OR (SELECT COUNT(*) FROM gold.fact_segmento_tienda WHERE tienda_key = @k) <> @segm_antes
        SET @fallas += N'B: los resultados de minería de la tienda no pasaron a su versión. ';
    SELECT @k = producto_key FROM gold.dim_producto WHERE producto_id = @p AND es_actual = 1;
    IF EXISTS (SELECT 1 FROM silver.ventas s JOIN gold.fact_ventas f ON f.linea_id = s.linea_id WHERE s.producto_id = @p AND f.producto_key <> @k)
        SET @fallas += N'B: hay ventas del producto que no apuntan a su versión. ';
    SELECT @k = proveedor_key FROM gold.dim_proveedor WHERE proveedor_id = @v AND es_actual = 1;
    IF EXISTS (SELECT 1 FROM silver.ventas s JOIN gold.fact_ventas f ON f.linea_id = s.linea_id WHERE s.proveedor_id = @v AND f.proveedor_key <> @k)
        SET @fallas += N'B: hay ventas del proveedor que no apuntan a su versión. ';

    -- en ninguna de las tres dimensiones quedan vigencias solapadas
    IF EXISTS (SELECT 1 FROM gold.dim_tienda a JOIN gold.dim_tienda b ON b.tienda_id = a.tienda_id AND b.tienda_key > a.tienda_key
               AND a.valido_desde <= b.valido_hasta AND b.valido_desde <= a.valido_hasta)
       OR EXISTS (SELECT 1 FROM gold.dim_producto a JOIN gold.dim_producto b ON b.producto_id = a.producto_id AND b.producto_key > a.producto_key
               AND a.valido_desde <= b.valido_hasta AND b.valido_desde <= a.valido_hasta)
       OR EXISTS (SELECT 1 FROM gold.dim_proveedor a JOIN gold.dim_proveedor b ON b.proveedor_id = a.proveedor_id AND b.proveedor_key > a.proveedor_key
               AND a.valido_desde <= b.valido_hasta AND b.valido_desde <= a.valido_hasta)
        SET @fallas += N'B: quedaron vigencias solapadas. ';
    PRINT N'B. Carga de Oro con la corrección: terminó sin errores.';

    ROLLBACK TRANSACTION;
    IF @fallas <> N''
        THROW 50901, @fallas, 1;
    PRINT N'RESULTADO: CORRECTO (A y B). La transacción se deshizo: la base no cambió.';
END TRY
BEGIN CATCH
    SET @error = ERROR_MESSAGE();
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    -- si falló el procedimiento, su CATCH ya deshizo la transacción y dejó la causa en control.error_carga:
    -- se lee y se borra, porque el lote de prueba ya no existe
    SELECT TOP (1) @causa = mensaje FROM control.error_carga WHERE lote_id = @lote ORDER BY error_id DESC;
    DELETE FROM control.error_carga WHERE lote_id = @lote AND NOT EXISTS (SELECT 1 FROM control.lote_carga WHERE lote_id = @lote);
    PRINT N'RESULTADO: FALLÓ · ' + ISNULL(@causa, @error);
    THROW;
END CATCH;

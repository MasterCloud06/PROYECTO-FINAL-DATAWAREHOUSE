/* =====================================================================
   ÁMBAR · INF432 · 03_gold/04_usp_cargar_oro.sql
   Un procedimiento carga Plata → Oro (requisito R4), re-ejecutable sin
   duplicar: todas las dimensiones se cargan por MERGE sobre su clave de
   negocio y los hechos por inserción/actualización/borrado sobre su clave
   natural (linea_id, tienda×mes, condado×año).
     SCD1: dim_condado, dim_geografia, dim_categoria y los atributos SCD1
           de dim_producto y dim_tienda (se sobrescriben en todas las versiones).
     SCD2: dim_proveedor (nombre), dim_producto (descripción, categoría,
           proveedor, volumen, pack) y dim_tienda (nombre, dirección, ciudad,
           código postal). La vigencia de cada versión se toma de la propia
           historia de ventas: una versión empieza el primer día en que se
           observa el nuevo valor y termina el día anterior a la siguiente.
           Regla O-SCD-01: un valor que aparece un solo día observado y
           vuelve al anterior al día siguiente se considera ruido y no abre
           versión (la línea conserva su categoría y proveedor reales en
           fact_ventas porque estos tienen su propia clave en el hecho).
           Correcciones históricas: si la fuente corregida fusiona versiones,
           los hechos se resuelven contra la historia recalculada en esta
           carga (#xx_ver), se re-apuntan y las versiones viejas se borran
           (prueba: sql/05_pruebas/01_prueba_oro_correcciones.sql).
   Cifras de control PLATA->ORO: filas, importe, litros y claves de negocio.
   ===================================================================== */
USE DW_AMBAR;
GO

IF NOT EXISTS (SELECT 1 FROM control.regla_calidad WHERE regla_id = 'O-SCD-01')
    INSERT INTO control.regla_calidad (regla_id, entidad, tipo, descripcion, accion)
    VALUES ('O-SCD-01', N'ORO (SCD2)', 'CORRECCION',
            N'Valor de un atributo SCD2 que aparece un solo día observado y vuelve al valor anterior el día observado siguiente.',
            N'Se considera ruido de captura y no abre versión; el hecho conserva sus claves reales de categoría y proveedor.');
GO

CREATE OR ALTER PROCEDURE gold.usp_cargar_oro
    @lote_id INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @proc NVARCHAR(128) = N'gold.usp_cargar_oro', @objeto NVARCHAR(128) = N'gold.*',
            @inicio DATETIME2(3) = SYSDATETIME(), @msg NVARCHAR(4000),
            @ins BIGINT, @upd BIGINT, @del BIGINT, @leidas BIGINT, @ruido BIGINT,
            @n_origen BIGINT, @n_dest BIGINT, @m_origen DECIMAL(19,2), @m_dest DECIMAL(19,2),
            @fin_datos DATE, @hasta_fecha DATE, @obs BIGINT;
    DECLARE @acciones TABLE (accion NVARCHAR(10) NOT NULL);

    BEGIN TRY
        IF NOT EXISTS (SELECT 1 FROM silver.ventas)
            THROW 50030, N'La capa Plata está vacía: ejecute antes silver.usp_cargar_plata.', 1;
        SELECT @fin_datos = MAX(fecha) FROM silver.ventas;
        SET @hasta_fecha = DATEFROMPARTS(YEAR(@fin_datos) + 1, 12, 31);   -- cubre el horizonte de pronóstico

        BEGIN TRANSACTION;

        /* ============ 1. dim_fecha: generada (no viene de ninguna fuente) ============ */
        EXEC gold.usp_generar_dim_fecha @desde = '2020-01-01', @hasta = @hasta_fecha, @lote_id = @lote_id;

        /* ============ 2. dim_condado (SCD1) ============ */
        SELECT @inicio = SYSDATETIME(), @objeto = N'gold.dim_condado';
        DELETE FROM @acciones;
        MERGE gold.dim_condado AS t
        USING (SELECT p.condado_fips, p.condado, CONVERT(CHAR(2), 'IA') AS estado, p.poblacion, p.anio
               FROM silver.poblacion_condado p
               WHERE p.anio = (SELECT MAX(x.anio) FROM silver.poblacion_condado x WHERE x.condado_fips = p.condado_fips)) AS s
        ON t.condado_fips = s.condado_fips
        WHEN MATCHED AND EXISTS (SELECT s.condado, s.poblacion, s.anio EXCEPT SELECT t.condado, t.poblacion_ultima, t.anio_poblacion) THEN
            UPDATE SET condado = s.condado, poblacion_ultima = s.poblacion, anio_poblacion = s.anio,
                       lote_id = @lote_id, actualizado_en = SYSDATETIME()
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (condado_fips, condado, estado, poblacion_ultima, anio_poblacion, lote_id)
            VALUES (s.condado_fips, s.condado, s.estado, s.poblacion, s.anio, @lote_id)
        OUTPUT $action INTO @acciones;
        SELECT @ins = COUNT(CASE WHEN accion = N'INSERT' THEN 1 END), @upd = COUNT(CASE WHEN accion = N'UPDATE' THEN 1 END) FROM @acciones;
        SELECT @leidas = COUNT(DISTINCT condado_fips) FROM silver.poblacion_condado;
        EXEC control.usp_registrar_paso @lote_id, 'ORO', @proc, @objeto, @inicio, @filas_leidas = @leidas,
             @filas_insertadas = @ins, @filas_actualizadas = @upd, @filas_sin_cambio = NULL;

        /* ============ 3. dim_geografia (SCD1) ============ */
        SELECT @inicio = SYSDATETIME(), @objeto = N'gold.dim_geografia';
        DELETE FROM @acciones;
        MERGE gold.dim_geografia AS t
        USING (SELECT DISTINCT v.codigo_postal, v.ciudad, v.condado_fips, ISNULL(c.condado, v.condado) AS condado,
                      CONVERT(CHAR(2), 'IA') AS estado
               FROM silver.ventas v
               LEFT JOIN gold.dim_condado c ON c.condado_fips = v.condado_fips
               WHERE v.codigo_postal IS NOT NULL AND v.ciudad IS NOT NULL AND v.condado_fips IS NOT NULL) AS s
        ON t.codigo_postal = s.codigo_postal AND t.ciudad = s.ciudad AND t.condado_fips = s.condado_fips
        WHEN MATCHED AND t.condado <> s.condado THEN
            UPDATE SET condado = s.condado, lote_id = @lote_id, actualizado_en = SYSDATETIME()
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (codigo_postal, ciudad, condado_fips, condado, estado, lote_id)
            VALUES (s.codigo_postal, s.ciudad, s.condado_fips, s.condado, s.estado, @lote_id)
        OUTPUT $action INTO @acciones;
        SELECT @ins = COUNT(CASE WHEN accion = N'INSERT' THEN 1 END), @upd = COUNT(CASE WHEN accion = N'UPDATE' THEN 1 END) FROM @acciones;
        EXEC control.usp_registrar_paso @lote_id, 'ORO', @proc, @objeto, @inicio, @filas_insertadas = @ins, @filas_actualizadas = @upd;

        /* ============ 4. dim_categoria (SCD1) con familia de silver.ref_familia_categoria ============ */
        SELECT @inicio = SYSDATETIME(), @objeto = N'gold.dim_categoria';
        DELETE FROM @acciones;
        MERGE gold.dim_categoria AS t
        USING (SELECT x.categoria_codigo, x.categoria, ISNULL(f.familia, N'Especialidades y otros') AS familia
               FROM (SELECT DISTINCT categoria_codigo, categoria FROM silver.ventas) x
               OUTER APPLY (SELECT TOP (1) r.familia FROM silver.ref_familia_categoria r
                            WHERE x.categoria LIKE r.patron ORDER BY r.prioridad) f) AS s
        ON t.categoria_codigo = s.categoria_codigo
        WHEN MATCHED AND EXISTS (SELECT s.categoria, s.familia EXCEPT SELECT t.categoria, t.familia) THEN
            UPDATE SET categoria = s.categoria, familia = s.familia, lote_id = @lote_id, actualizado_en = SYSDATETIME()
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (categoria_codigo, categoria, familia, lote_id) VALUES (s.categoria_codigo, s.categoria, s.familia, @lote_id)
        OUTPUT $action INTO @acciones;
        SELECT @ins = COUNT(CASE WHEN accion = N'INSERT' THEN 1 END), @upd = COUNT(CASE WHEN accion = N'UPDATE' THEN 1 END) FROM @acciones;
        EXEC control.usp_registrar_paso @lote_id, 'ORO', @proc, @objeto, @inicio, @filas_insertadas = @ins, @filas_actualizadas = @upd;

        /* ============ 5. dim_proveedor (SCD2 sobre el nombre) ============ */
        SELECT @inicio = SYSDATETIME(), @objeto = N'gold.dim_proveedor';
        -- 5.1 nombre dominante por proveedor y día observado
        SELECT x.proveedor_id, x.fecha, x.proveedor, ROW_NUMBER() OVER (PARTITION BY x.proveedor_id ORDER BY x.fecha) AS n
        INTO #pv_dia
        FROM (SELECT proveedor_id, fecha, proveedor,
                     ROW_NUMBER() OVER (PARTITION BY proveedor_id, fecha ORDER BY COUNT(*) DESC, MAX(bronze_id) DESC) AS rn
              FROM silver.ventas WHERE proveedor_id IS NOT NULL AND proveedor IS NOT NULL
              GROUP BY proveedor_id, fecha, proveedor) x
        WHERE x.rn = 1;
        CREATE UNIQUE CLUSTERED INDEX IX_pv_dia ON #pv_dia (proveedor_id, n);
        -- 5.2 regla O-SCD-01 (ruido de un día)
        UPDATE c SET proveedor = a.proveedor
        FROM #pv_dia c
        JOIN #pv_dia a ON a.proveedor_id = c.proveedor_id AND a.n = c.n - 1
        JOIN #pv_dia s ON s.proveedor_id = c.proveedor_id AND s.n = c.n + 1
        WHERE c.proveedor <> a.proveedor AND a.proveedor = s.proveedor;
        SET @ruido = @@ROWCOUNT;
        -- 5.3 islas de valores iguales → versiones
        ;WITH c AS (SELECT d.*, CASE WHEN LAG(d.proveedor) OVER (PARTITION BY d.proveedor_id ORDER BY d.fecha) = d.proveedor
                                     THEN 0 ELSE 1 END AS nueva FROM #pv_dia d),
              g AS (SELECT c.*, SUM(c.nueva) OVER (PARTITION BY c.proveedor_id ORDER BY c.fecha ROWS UNBOUNDED PRECEDING) AS isla FROM c),
              i AS (SELECT proveedor_id, isla, MIN(fecha) AS desde, MAX(proveedor) AS proveedor FROM g GROUP BY proveedor_id, isla)
        SELECT proveedor_id, proveedor, desde AS valido_desde,
               ISNULL(DATEADD(DAY, -1, LEAD(desde) OVER (PARTITION BY proveedor_id ORDER BY desde)), '99991231') AS valido_hasta,
               CONVERT(BIT, CASE WHEN LEAD(desde) OVER (PARTITION BY proveedor_id ORDER BY desde) IS NULL THEN 1 ELSE 0 END) AS es_actual,
               CONVERT(SMALLINT, ROW_NUMBER() OVER (PARTITION BY proveedor_id ORDER BY desde)) AS version
        INTO #pv_ver FROM i;
        CREATE UNIQUE CLUSTERED INDEX IX_pv_ver ON #pv_ver (proveedor_id, valido_desde);

        DELETE FROM @acciones;
        MERGE gold.dim_proveedor AS t
        USING #pv_ver AS s ON t.proveedor_id = s.proveedor_id AND t.valido_desde = s.valido_desde
        WHEN MATCHED AND EXISTS (SELECT s.proveedor, s.valido_hasta, s.es_actual, s.version
                                 EXCEPT SELECT t.proveedor, t.valido_hasta, t.es_actual, t.version) THEN
            UPDATE SET proveedor = s.proveedor, valido_hasta = s.valido_hasta, es_actual = s.es_actual,
                       version = s.version, lote_id = @lote_id
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (proveedor_id, proveedor, valido_desde, valido_hasta, es_actual, version, lote_id)
            VALUES (s.proveedor_id, s.proveedor, s.valido_desde, s.valido_hasta, s.es_actual, s.version, @lote_id)
        OUTPUT $action INTO @acciones;
        SELECT @ins = COUNT(CASE WHEN accion = N'INSERT' THEN 1 END), @upd = COUNT(CASE WHEN accion = N'UPDATE' THEN 1 END) FROM @acciones;
        SELECT @leidas = COUNT(*) FROM #pv_ver;
        SET @msg = CONCAT(N'Versiones: ', @leidas, N' de ', (SELECT COUNT(DISTINCT proveedor_id) FROM #pv_ver),
                          N' proveedores; días de ruido absorbidos (O-SCD-01): ', @ruido);
        EXEC control.usp_registrar_paso @lote_id, 'ORO', @proc, @objeto, @inicio, @filas_leidas = @leidas,
             @filas_insertadas = @ins, @filas_actualizadas = @upd, @mensaje = @msg;
        INSERT INTO control.bitacora_transformacion (lote_id, entidad, regla_id, filas_afectadas, detalle)
        VALUES (@lote_id, N'ORO (SCD2) dim_proveedor', 'O-SCD-01', @ruido, N'Días observados cuyo nombre se reemplazó por el del día anterior.');

        /* ============ 6. dim_producto (SCD2 + atributos SCD1 del catálogo) ============ */
        SELECT @inicio = SYSDATETIME(), @objeto = N'gold.dim_producto';
        SELECT x.producto_id, x.fecha, x.descripcion, x.categoria_codigo, x.proveedor_id, x.volumen_ml, x.pack,
               ROW_NUMBER() OVER (PARTITION BY x.producto_id ORDER BY x.fecha) AS n
        INTO #pd_dia
        FROM (SELECT producto_id, fecha, descripcion, categoria_codigo, proveedor_id, volumen_ml, pack,
                     ROW_NUMBER() OVER (PARTITION BY producto_id, fecha ORDER BY COUNT(*) DESC, MAX(bronze_id) DESC) AS rn
              FROM silver.ventas
              GROUP BY producto_id, fecha, descripcion, categoria_codigo, proveedor_id, volumen_ml, pack) x
        WHERE x.rn = 1;
        CREATE UNIQUE CLUSTERED INDEX IX_pd_dia ON #pd_dia (producto_id, n);
        UPDATE c SET descripcion = a.descripcion, categoria_codigo = a.categoria_codigo, proveedor_id = a.proveedor_id,
                     volumen_ml = a.volumen_ml, pack = a.pack
        FROM #pd_dia c
        JOIN #pd_dia a ON a.producto_id = c.producto_id AND a.n = c.n - 1
        JOIN #pd_dia s ON s.producto_id = c.producto_id AND s.n = c.n + 1
        WHERE EXISTS (SELECT c.descripcion, c.categoria_codigo, c.proveedor_id, c.volumen_ml, c.pack
                      EXCEPT SELECT a.descripcion, a.categoria_codigo, a.proveedor_id, a.volumen_ml, a.pack)
          AND NOT EXISTS (SELECT a.descripcion, a.categoria_codigo, a.proveedor_id, a.volumen_ml, a.pack
                          EXCEPT SELECT s.descripcion, s.categoria_codigo, s.proveedor_id, s.volumen_ml, s.pack);
        SET @ruido = @@ROWCOUNT;
        ;WITH c AS (SELECT d.*, CONCAT(d.descripcion, N'|', d.categoria_codigo, N'|', ISNULL(CONVERT(VARCHAR(12), d.proveedor_id), 'NULL'),
                                       N'|', d.volumen_ml, N'|', d.pack) AS h FROM #pd_dia d),
              c2 AS (SELECT c.*, CASE WHEN LAG(c.h) OVER (PARTITION BY c.producto_id ORDER BY c.fecha) = c.h THEN 0 ELSE 1 END AS nueva FROM c),
              g AS (SELECT c2.*, SUM(c2.nueva) OVER (PARTITION BY c2.producto_id ORDER BY c2.fecha ROWS UNBOUNDED PRECEDING) AS isla FROM c2),
              i AS (SELECT producto_id, isla, MIN(fecha) AS desde, MAX(descripcion) AS descripcion, MAX(categoria_codigo) AS categoria_codigo,
                           MAX(proveedor_id) AS proveedor_id, MAX(volumen_ml) AS volumen_ml, MAX(pack) AS pack
                    FROM g GROUP BY producto_id, isla)
        SELECT i.producto_id, i.descripcion, i.categoria_codigo, i.proveedor_id, i.volumen_ml, i.pack, i.desde AS valido_desde,
               ISNULL(DATEADD(DAY, -1, LEAD(i.desde) OVER (PARTITION BY i.producto_id ORDER BY i.desde)), '99991231') AS valido_hasta,
               CONVERT(BIT, CASE WHEN LEAD(i.desde) OVER (PARTITION BY i.producto_id ORDER BY i.desde) IS NULL THEN 1 ELSE 0 END) AS es_actual,
               CONVERT(SMALLINT, ROW_NUMBER() OVER (PARTITION BY i.producto_id ORDER BY i.desde)) AS version
        INTO #pd_ver FROM i;
        CREATE UNIQUE CLUSTERED INDEX IX_pd_ver ON #pd_ver (producto_id, valido_desde);

        DELETE FROM @acciones;
        MERGE gold.dim_producto AS t
        USING (SELECT v.producto_id, v.descripcion, v.categoria_codigo,
                      ISNULL(dc.categoria, N'DESCONOCIDA') AS categoria, ISNULL(dc.familia, N'Desconocida') AS familia,
                      ISNULL(v.proveedor_id, -1) AS proveedor_id, ISNULL(pa.proveedor, N'DESCONOCIDO') AS proveedor,
                      v.volumen_ml, v.pack,
                      CASE WHEN v.volumen_ml <= 200  THEN N'Miniatura (hasta 200 ml)'
                           WHEN v.volumen_ml <= 500  THEN N'Pequeño (201-500 ml)'
                           WHEN v.volumen_ml <= 800  THEN N'Estándar (750 ml)'
                           WHEN v.volumen_ml <= 1200 THEN N'Litro (1 L)'
                           WHEN v.volumen_ml <= 1800 THEN N'Grande (1,75 L)'
                           ELSE N'Extra grande (más de 1,8 L)' END AS tamano_envase,
                      sp.graduacion_proof, sp.edad_anios, sp.upc, sp.fecha_alta, sp.precio_botella, sp.costo_botella,
                      CASE WHEN sp.precio_botella IS NULL OR ISNULL(sp.volumen_ml, 0) = 0 THEN N'Sin precio de catálogo'
                           WHEN sp.precio_botella * 750.0 / sp.volumen_ml < 12 THEN N'Económico'
                           WHEN sp.precio_botella * 750.0 / sp.volumen_ml < 25 THEN N'Estándar'
                           WHEN sp.precio_botella * 750.0 / sp.volumen_ml < 45 THEN N'Premium'
                           ELSE N'Súper premium' END AS segmento_precio,
                      CONVERT(BIT, CASE WHEN sp.producto_id IS NULL THEN 0 ELSE 1 END) AS en_catalogo,
                      v.valido_desde, v.valido_hasta, v.es_actual, v.version
               FROM #pd_ver v
               LEFT JOIN gold.dim_categoria dc ON dc.categoria_codigo = v.categoria_codigo
               LEFT JOIN #pv_ver pa ON pa.proveedor_id = v.proveedor_id AND pa.es_actual = 1    -- nombre vigente del proveedor
               LEFT JOIN silver.productos sp ON sp.producto_id = v.producto_id) AS s
        ON t.producto_id = s.producto_id AND t.valido_desde = s.valido_desde
        WHEN MATCHED AND EXISTS (SELECT s.descripcion, s.categoria_codigo, s.categoria, s.familia, s.proveedor_id, s.proveedor, s.volumen_ml,
                                        s.pack, s.tamano_envase, s.graduacion_proof, s.edad_anios, s.upc, s.fecha_alta, s.precio_botella,
                                        s.costo_botella, s.segmento_precio, s.en_catalogo, s.valido_hasta, s.es_actual, s.version
                                 EXCEPT
                                 SELECT t.descripcion, t.categoria_codigo, t.categoria, t.familia, t.proveedor_id, t.proveedor, t.volumen_ml,
                                        t.pack, t.tamano_envase, t.graduacion_proof, t.edad_anios, t.upc, t.fecha_alta, t.precio_botella,
                                        t.costo_botella, t.segmento_precio, t.en_catalogo, t.valido_hasta, t.es_actual, t.version) THEN
            UPDATE SET descripcion = s.descripcion, categoria_codigo = s.categoria_codigo, categoria = s.categoria, familia = s.familia,
                       proveedor_id = s.proveedor_id, proveedor = s.proveedor, volumen_ml = s.volumen_ml, pack = s.pack,
                       tamano_envase = s.tamano_envase, graduacion_proof = s.graduacion_proof, edad_anios = s.edad_anios, upc = s.upc,
                       fecha_alta = s.fecha_alta, precio_botella = s.precio_botella, costo_botella = s.costo_botella,
                       segmento_precio = s.segmento_precio, en_catalogo = s.en_catalogo, valido_hasta = s.valido_hasta,
                       es_actual = s.es_actual, version = s.version, lote_id = @lote_id
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (producto_id, descripcion, categoria_codigo, categoria, familia, proveedor_id, proveedor, volumen_ml, pack,
                    tamano_envase, graduacion_proof, edad_anios, upc, fecha_alta, precio_botella, costo_botella, segmento_precio,
                    en_catalogo, valido_desde, valido_hasta, es_actual, version, lote_id)
            VALUES (s.producto_id, s.descripcion, s.categoria_codigo, s.categoria, s.familia, s.proveedor_id, s.proveedor, s.volumen_ml,
                    s.pack, s.tamano_envase, s.graduacion_proof, s.edad_anios, s.upc, s.fecha_alta, s.precio_botella, s.costo_botella,
                    s.segmento_precio, s.en_catalogo, s.valido_desde, s.valido_hasta, s.es_actual, s.version, @lote_id)
        OUTPUT $action INTO @acciones;
        SELECT @ins = COUNT(CASE WHEN accion = N'INSERT' THEN 1 END), @upd = COUNT(CASE WHEN accion = N'UPDATE' THEN 1 END) FROM @acciones;
        SELECT @leidas = COUNT(*) FROM #pd_ver;
        SET @msg = CONCAT(N'Versiones: ', @leidas, N' de ', (SELECT COUNT(DISTINCT producto_id) FROM #pd_ver),
                          N' productos; días de ruido absorbidos (O-SCD-01): ', @ruido);
        EXEC control.usp_registrar_paso @lote_id, 'ORO', @proc, @objeto, @inicio, @filas_leidas = @leidas,
             @filas_insertadas = @ins, @filas_actualizadas = @upd, @mensaje = @msg;
        INSERT INTO control.bitacora_transformacion (lote_id, entidad, regla_id, filas_afectadas, detalle)
        VALUES (@lote_id, N'ORO (SCD2) dim_producto', 'O-SCD-01', @ruido, N'Días observados cuyos atributos se reemplazaron por los del día anterior.');

        /* ============ 7. dim_tienda (SCD2 + atributos SCD1 del registro oficial) ============ */
        SELECT @inicio = SYSDATETIME(), @objeto = N'gold.dim_tienda';
        SELECT x.tienda_id, x.fecha, x.nombre_tienda, x.direccion, x.ciudad, x.codigo_postal,
               ROW_NUMBER() OVER (PARTITION BY x.tienda_id ORDER BY x.fecha) AS n
        INTO #td_dia
        FROM (SELECT tienda_id, fecha, nombre_tienda, ISNULL(direccion, N'DESCONOCIDA') AS direccion,
                     ISNULL(ciudad, N'DESCONOCIDA') AS ciudad, ISNULL(codigo_postal, '00000') AS codigo_postal,
                     ROW_NUMBER() OVER (PARTITION BY tienda_id, fecha ORDER BY COUNT(*) DESC, MAX(bronze_id) DESC) AS rn
              FROM silver.ventas
              GROUP BY tienda_id, fecha, nombre_tienda, ISNULL(direccion, N'DESCONOCIDA'), ISNULL(ciudad, N'DESCONOCIDA'),
                       ISNULL(codigo_postal, '00000')) x
        WHERE x.rn = 1;
        CREATE UNIQUE CLUSTERED INDEX IX_td_dia ON #td_dia (tienda_id, n);
        UPDATE c SET nombre_tienda = a.nombre_tienda, direccion = a.direccion, ciudad = a.ciudad, codigo_postal = a.codigo_postal
        FROM #td_dia c
        JOIN #td_dia a ON a.tienda_id = c.tienda_id AND a.n = c.n - 1
        JOIN #td_dia s ON s.tienda_id = c.tienda_id AND s.n = c.n + 1
        WHERE EXISTS (SELECT c.nombre_tienda, c.direccion, c.ciudad, c.codigo_postal
                      EXCEPT SELECT a.nombre_tienda, a.direccion, a.ciudad, a.codigo_postal)
          AND NOT EXISTS (SELECT a.nombre_tienda, a.direccion, a.ciudad, a.codigo_postal
                          EXCEPT SELECT s.nombre_tienda, s.direccion, s.ciudad, s.codigo_postal);
        SET @ruido = @@ROWCOUNT;
        ;WITH c AS (SELECT d.*, CONCAT(d.nombre_tienda, N'|', d.direccion, N'|', d.ciudad, N'|', d.codigo_postal) AS h FROM #td_dia d),
              c2 AS (SELECT c.*, CASE WHEN LAG(c.h) OVER (PARTITION BY c.tienda_id ORDER BY c.fecha) = c.h THEN 0 ELSE 1 END AS nueva FROM c),
              g AS (SELECT c2.*, SUM(c2.nueva) OVER (PARTITION BY c2.tienda_id ORDER BY c2.fecha ROWS UNBOUNDED PRECEDING) AS isla FROM c2),
              i AS (SELECT tienda_id, isla, MIN(fecha) AS desde, MAX(nombre_tienda) AS nombre_tienda, MAX(direccion) AS direccion,
                           MAX(ciudad) AS ciudad, MAX(codigo_postal) AS codigo_postal
                    FROM g GROUP BY tienda_id, isla)
        SELECT i.tienda_id, i.nombre_tienda, i.direccion, i.ciudad, i.codigo_postal, i.desde AS valido_desde,
               ISNULL(DATEADD(DAY, -1, LEAD(i.desde) OVER (PARTITION BY i.tienda_id ORDER BY i.desde)), '99991231') AS valido_hasta,
               CONVERT(BIT, CASE WHEN LEAD(i.desde) OVER (PARTITION BY i.tienda_id ORDER BY i.desde) IS NULL THEN 1 ELSE 0 END) AS es_actual,
               CONVERT(SMALLINT, ROW_NUMBER() OVER (PARTITION BY i.tienda_id ORDER BY i.desde)) AS version
        INTO #td_ver FROM i;
        CREATE UNIQUE CLUSTERED INDEX IX_td_ver ON #td_ver (tienda_id, valido_desde);

        DELETE FROM @acciones;
        MERGE gold.dim_tienda AS t
        USING (SELECT v.tienda_id, v.nombre_tienda, act.nombre_tienda AS nombre_actual,
                      ISNULL(cn.cadena, N'INDEPENDIENTE') AS cadena, ISNULL(cn.canal, N'Otro') AS canal,
                      v.direccion, v.ciudad, CONVERT(CHAR(5), v.codigo_postal) AS codigo_postal,
                      CASE st.estado_licencia WHEN 'A' THEN N'Activa' WHEN 'I' THEN N'Inactiva' ELSE N'Sin registro' END AS estado_licencia,
                      st.latitud, st.longitud, cp.primera_compra, cp.ultima_compra,
                      v.valido_desde, v.valido_hasta, v.es_actual, v.version
               FROM #td_ver v
               JOIN #td_ver act ON act.tienda_id = v.tienda_id AND act.es_actual = 1
               OUTER APPLY (SELECT TOP (1) r.cadena, r.canal FROM silver.ref_canal_tienda r
                            WHERE v.nombre_tienda LIKE r.patron ORDER BY r.prioridad) cn
               LEFT JOIN silver.tiendas st ON st.tienda_id = v.tienda_id
               LEFT JOIN (SELECT tienda_id, MIN(fecha) AS primera_compra, MAX(fecha) AS ultima_compra
                          FROM silver.ventas WHERE es_devolucion = 0 GROUP BY tienda_id) cp ON cp.tienda_id = v.tienda_id) AS s
        ON t.tienda_id = s.tienda_id AND t.valido_desde = s.valido_desde
        WHEN MATCHED AND EXISTS (SELECT s.nombre_tienda, s.nombre_actual, s.cadena, s.canal, s.direccion, s.ciudad, s.codigo_postal,
                                        s.estado_licencia, s.latitud, s.longitud, s.primera_compra, s.ultima_compra,
                                        s.valido_hasta, s.es_actual, s.version
                                 EXCEPT
                                 SELECT t.nombre_tienda, t.nombre_actual, t.cadena, t.canal, t.direccion, t.ciudad, t.codigo_postal,
                                        t.estado_licencia, t.latitud, t.longitud, t.primera_compra, t.ultima_compra,
                                        t.valido_hasta, t.es_actual, t.version) THEN
            UPDATE SET nombre_tienda = s.nombre_tienda, nombre_actual = s.nombre_actual, cadena = s.cadena, canal = s.canal,
                       direccion = s.direccion, ciudad = s.ciudad, codigo_postal = s.codigo_postal, estado_licencia = s.estado_licencia,
                       latitud = s.latitud, longitud = s.longitud, primera_compra = s.primera_compra, ultima_compra = s.ultima_compra,
                       valido_hasta = s.valido_hasta, es_actual = s.es_actual, version = s.version, lote_id = @lote_id
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (tienda_id, nombre_tienda, nombre_actual, cadena, canal, direccion, ciudad, codigo_postal, estado_licencia,
                    latitud, longitud, primera_compra, ultima_compra, valido_desde, valido_hasta, es_actual, version, lote_id)
            VALUES (s.tienda_id, s.nombre_tienda, s.nombre_actual, s.cadena, s.canal, s.direccion, s.ciudad, s.codigo_postal,
                    s.estado_licencia, s.latitud, s.longitud, s.primera_compra, s.ultima_compra, s.valido_desde, s.valido_hasta,
                    s.es_actual, s.version, @lote_id)
        OUTPUT $action INTO @acciones;
        SELECT @ins = COUNT(CASE WHEN accion = N'INSERT' THEN 1 END), @upd = COUNT(CASE WHEN accion = N'UPDATE' THEN 1 END) FROM @acciones;
        SELECT @leidas = COUNT(*) FROM #td_ver;
        SET @msg = CONCAT(N'Versiones: ', @leidas, N' de ', (SELECT COUNT(DISTINCT tienda_id) FROM #td_ver),
                          N' tiendas; días de ruido absorbidos (O-SCD-01): ', @ruido);
        EXEC control.usp_registrar_paso @lote_id, 'ORO', @proc, @objeto, @inicio, @filas_leidas = @leidas,
             @filas_insertadas = @ins, @filas_actualizadas = @upd, @mensaje = @msg;
        INSERT INTO control.bitacora_transformacion (lote_id, entidad, regla_id, filas_afectadas, detalle)
        VALUES (@lote_id, N'ORO (SCD2) dim_tienda', 'O-SCD-01', @ruido, N'Días observados cuyo nombre o dirección se reemplazó por el del día anterior.');

        /* ============ 8. fact_ventas (grano: línea de pedido) ============ */
        SELECT @inicio = SYSDATETIME(), @objeto = N'gold.fact_ventas';
        SELECT v.linea_id, v.numero_factura,
               CONVERT(INT, CONVERT(CHAR(8), v.fecha, 112)) AS fecha_key,
               ISNULL(dt.tienda_key, -1) AS tienda_key, ISNULL(dp.producto_key, -1) AS producto_key,
               ISNULL(dc.categoria_key, -1) AS categoria_key, ISNULL(dv.proveedor_key, -1) AS proveedor_key,
               ISNULL(dg.geografia_key, -1) AS geografia_key,
               v.botellas, v.litros, v.venta_usd,
               CONVERT(DECIMAL(12,2), v.botellas * v.costo_botella) AS costo_usd,
               CONVERT(DECIMAL(12,2), v.venta_usd - v.botellas * v.costo_botella) AS margen_usd,
               v.es_devolucion
        INTO #fv
        FROM silver.ventas v
        -- la versión se busca en la historia recalculada en esta carga (#xx_ver), no en la dimensión guardada: si una
        -- corrección de la fuente fusionó versiones, las viejas siguen en la dimensión hasta la limpieza de más abajo
        LEFT JOIN #td_ver            tv ON tv.tienda_id = v.tienda_id       AND v.fecha BETWEEN tv.valido_desde AND tv.valido_hasta
        LEFT JOIN gold.dim_tienda    dt ON dt.tienda_id = tv.tienda_id      AND dt.valido_desde = tv.valido_desde
        LEFT JOIN #pd_ver            pv ON pv.producto_id = v.producto_id   AND v.fecha BETWEEN pv.valido_desde AND pv.valido_hasta
        LEFT JOIN gold.dim_producto  dp ON dp.producto_id = pv.producto_id  AND dp.valido_desde = pv.valido_desde
        LEFT JOIN #pv_ver            vv ON vv.proveedor_id = v.proveedor_id AND v.fecha BETWEEN vv.valido_desde AND vv.valido_hasta
        LEFT JOIN gold.dim_proveedor dv ON dv.proveedor_id = vv.proveedor_id AND dv.valido_desde = vv.valido_desde
        LEFT JOIN gold.dim_categoria dc ON dc.categoria_codigo = v.categoria_codigo
        LEFT JOIN gold.dim_geografia dg ON dg.codigo_postal = v.codigo_postal AND dg.ciudad = v.ciudad AND dg.condado_fips = v.condado_fips;
        CREATE UNIQUE CLUSTERED INDEX IX_fv ON #fv (linea_id);

        DELETE t FROM gold.fact_ventas t WHERE NOT EXISTS (SELECT 1 FROM #fv s WHERE s.linea_id = t.linea_id);
        SET @del = @@ROWCOUNT;
        UPDATE t SET numero_factura = s.numero_factura, fecha_key = s.fecha_key, tienda_key = s.tienda_key, producto_key = s.producto_key,
                     categoria_key = s.categoria_key, proveedor_key = s.proveedor_key, geografia_key = s.geografia_key,
                     botellas = s.botellas, litros = s.litros, venta_usd = s.venta_usd, costo_usd = s.costo_usd,
                     margen_usd = s.margen_usd, es_devolucion = s.es_devolucion, lote_id = @lote_id
        FROM gold.fact_ventas t JOIN #fv s ON s.linea_id = t.linea_id
        WHERE EXISTS (SELECT s.numero_factura, s.fecha_key, s.tienda_key, s.producto_key, s.categoria_key, s.proveedor_key, s.geografia_key,
                             s.botellas, s.litros, s.venta_usd, s.costo_usd, s.margen_usd, s.es_devolucion
                      EXCEPT
                      SELECT t.numero_factura, t.fecha_key, t.tienda_key, t.producto_key, t.categoria_key, t.proveedor_key, t.geografia_key,
                             t.botellas, t.litros, t.venta_usd, t.costo_usd, t.margen_usd, t.es_devolucion);
        SET @upd = @@ROWCOUNT;
        INSERT INTO gold.fact_ventas (linea_id, numero_factura, fecha_key, tienda_key, producto_key, categoria_key, proveedor_key,
                                      geografia_key, botellas, litros, venta_usd, costo_usd, margen_usd, es_devolucion, lote_id)
        SELECT s.linea_id, s.numero_factura, s.fecha_key, s.tienda_key, s.producto_key, s.categoria_key, s.proveedor_key,
               s.geografia_key, s.botellas, s.litros, s.venta_usd, s.costo_usd, s.margen_usd, s.es_devolucion, @lote_id
        FROM #fv s
        WHERE NOT EXISTS (SELECT 1 FROM gold.fact_ventas t WHERE t.linea_id = s.linea_id);
        SET @ins = @@ROWCOUNT;
        SELECT @leidas = COUNT(*) FROM #fv;
        EXEC control.usp_registrar_paso @lote_id, 'ORO', @proc, @objeto, @inicio, @filas_leidas = @leidas,
             @filas_insertadas = @ins, @filas_actualizadas = @upd, @filas_sin_cambio = NULL,
             @mensaje = NULL;
        IF @del > 0
        BEGIN
            SET @msg = CONCAT(N'Líneas eliminadas por no existir ya en Plata: ', @del);
            UPDATE control.ejecucion_paso SET mensaje = @msg
            WHERE paso_id = (SELECT MAX(paso_id) FROM control.ejecucion_paso WHERE lote_id = @lote_id);
        END;

        /* versiones huérfanas (desaparecidas de Plata o fusionadas por una corrección, ya sin hechos que las usen) */
        DELETE d FROM gold.dim_producto d
        WHERE d.producto_key <> -1
          AND NOT EXISTS (SELECT 1 FROM #pd_ver s WHERE s.producto_id = d.producto_id AND s.valido_desde = d.valido_desde)
          AND NOT EXISTS (SELECT 1 FROM gold.fact_ventas f WHERE f.producto_key = d.producto_key);
        SET @obs = @@ROWCOUNT;
        DELETE d FROM gold.dim_proveedor d
        WHERE d.proveedor_key <> -1
          AND NOT EXISTS (SELECT 1 FROM #pv_ver s WHERE s.proveedor_id = d.proveedor_id AND s.valido_desde = d.valido_desde)
          AND NOT EXISTS (SELECT 1 FROM gold.fact_ventas f WHERE f.proveedor_key = d.proveedor_key);
        SET @obs += @@ROWCOUNT;
        IF @obs > 0
        BEGIN
            SET @msg = CONCAT(N'Versiones obsoletas borradas (producto y proveedor): ', @obs);
            UPDATE control.ejecucion_paso SET mensaje = CONCAT(mensaje + N' · ', @msg)
            WHERE paso_id = (SELECT MAX(paso_id) FROM control.ejecucion_paso WHERE lote_id = @lote_id);
        END;

        /* ============ 9. fact_ventas_tienda_mes (instantánea periódica densa) ============ */
        SELECT @inicio = SYSDATETIME(), @objeto = N'gold.fact_ventas_tienda_mes';
        ;WITH meses AS (
            SELECT DISTINCT inicio_mes FROM gold.dim_fecha WHERE fecha_key <> -1 AND fecha <= @fin_datos
        ), primera AS (
            SELECT tienda_id, DATEFROMPARTS(YEAR(MIN(fecha)), MONTH(MIN(fecha)), 1) AS mes_ini FROM silver.ventas GROUP BY tienda_id
        ), agg AS (
            SELECT v.tienda_id, DATEFROMPARTS(YEAR(v.fecha), MONTH(v.fecha), 1) AS mes,
                   COUNT(DISTINCT CASE WHEN v.es_devolucion = 0 THEN v.numero_factura END) AS pedidos,
                   COUNT(*) AS lineas, SUM(v.botellas) AS botellas, SUM(v.litros) AS litros, SUM(v.venta_usd) AS venta_usd,
                   COUNT(DISTINCT CASE WHEN v.es_devolucion = 0 THEN v.producto_id END) AS productos_distintos,
                   COUNT(DISTINCT CASE WHEN v.es_devolucion = 0 THEN v.fecha END) AS dias_con_pedido
            FROM silver.ventas v
            GROUP BY v.tienda_id, DATEFROMPARTS(YEAR(v.fecha), MONTH(v.fecha), 1)
        )
        SELECT p.tienda_id, CONVERT(INT, CONVERT(CHAR(8), m.inicio_mes, 112)) AS mes_key,
               ISNULL(dt.tienda_key, -1) AS tienda_key, ISNULL(dg.geografia_key, -1) AS geografia_key,
               ISNULL(a.pedidos, 0) AS pedidos, ISNULL(a.lineas, 0) AS lineas, ISNULL(a.botellas, 0) AS botellas,
               ISNULL(a.litros, 0) AS litros, ISNULL(a.venta_usd, 0) AS venta_usd,
               ISNULL(a.productos_distintos, 0) AS productos_distintos, CONVERT(TINYINT, ISNULL(a.dias_con_pedido, 0)) AS dias_con_pedido,
               CONVERT(BIT, CASE WHEN ISNULL(a.pedidos, 0) > 0 THEN 1 ELSE 0 END) AS es_activa
        INTO #tm
        FROM primera p
        JOIN meses m ON m.inicio_mes >= p.mes_ini
        LEFT JOIN agg a ON a.tienda_id = p.tienda_id AND a.mes = m.inicio_mes
        OUTER APPLY (SELECT TOP (1) d.tienda_key FROM #td_ver r      -- versión de la historia recalculada en esta carga
                     JOIN gold.dim_tienda d ON d.tienda_id = r.tienda_id AND d.valido_desde = r.valido_desde
                     WHERE r.tienda_id = p.tienda_id AND r.valido_desde <= EOMONTH(m.inicio_mes)
                     ORDER BY r.valido_desde DESC) dt
        OUTER APPLY (SELECT TOP (1) v.codigo_postal, v.ciudad, v.condado_fips FROM silver.ventas v
                     WHERE v.tienda_id = p.tienda_id AND v.fecha <= EOMONTH(m.inicio_mes)
                     ORDER BY v.fecha DESC) ug
        LEFT JOIN gold.dim_geografia dg ON dg.codigo_postal = ug.codigo_postal AND dg.ciudad = ug.ciudad AND dg.condado_fips = ug.condado_fips;

        DELETE FROM @acciones;
        MERGE gold.fact_ventas_tienda_mes AS t
        USING #tm AS s ON t.tienda_id = s.tienda_id AND t.mes_key = s.mes_key
        WHEN MATCHED AND EXISTS (SELECT s.tienda_key, s.geografia_key, s.pedidos, s.lineas, s.botellas, s.litros, s.venta_usd,
                                        s.productos_distintos, s.dias_con_pedido, s.es_activa
                                 EXCEPT
                                 SELECT t.tienda_key, t.geografia_key, t.pedidos, t.lineas, t.botellas, t.litros, t.venta_usd,
                                        t.productos_distintos, t.dias_con_pedido, t.es_activa) THEN
            UPDATE SET tienda_key = s.tienda_key, geografia_key = s.geografia_key, pedidos = s.pedidos, lineas = s.lineas,
                       botellas = s.botellas, litros = s.litros, venta_usd = s.venta_usd, productos_distintos = s.productos_distintos,
                       dias_con_pedido = s.dias_con_pedido, es_activa = s.es_activa, lote_id = @lote_id
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (tienda_id, mes_key, tienda_key, geografia_key, pedidos, lineas, botellas, litros, venta_usd,
                    productos_distintos, dias_con_pedido, es_activa, lote_id)
            VALUES (s.tienda_id, s.mes_key, s.tienda_key, s.geografia_key, s.pedidos, s.lineas, s.botellas, s.litros, s.venta_usd,
                    s.productos_distintos, s.dias_con_pedido, s.es_activa, @lote_id)
        WHEN NOT MATCHED BY SOURCE THEN DELETE
        OUTPUT $action INTO @acciones;
        SELECT @ins = COUNT(CASE WHEN accion = N'INSERT' THEN 1 END), @upd = COUNT(CASE WHEN accion = N'UPDATE' THEN 1 END),
               @del = COUNT(CASE WHEN accion = N'DELETE' THEN 1 END) FROM @acciones;
        SELECT @leidas = COUNT(*) FROM #tm;
        SET @msg = CASE WHEN @del > 0 THEN CONCAT(N'Filas eliminadas: ', @del) END;
        EXEC control.usp_registrar_paso @lote_id, 'ORO', @proc, @objeto, @inicio, @filas_leidas = @leidas,
             @filas_insertadas = @ins, @filas_actualizadas = @upd, @mensaje = @msg;

        /* versiones de tienda que ya no están en la historia recalculada: los resultados de minería pasan a la versión
           vigente de su tienda, y la versión vieja se borra cuando ya nada la usa (ventas y mensual ya se re-apuntaron) */
        UPDATE f SET tienda_key = va.tienda_key
        FROM gold.fact_segmento_tienda f
        JOIN gold.dim_tienda d  ON d.tienda_key = f.tienda_key
        JOIN #td_ver r          ON r.tienda_id = d.tienda_id AND r.es_actual = 1
        JOIN gold.dim_tienda va ON va.tienda_id = r.tienda_id AND va.valido_desde = r.valido_desde
        WHERE NOT EXISTS (SELECT 1 FROM #td_ver s WHERE s.tienda_id = d.tienda_id AND s.valido_desde = d.valido_desde);
        SET @upd = @@ROWCOUNT;
        UPDATE f SET tienda_key = va.tienda_key
        FROM gold.fact_riesgo_tienda f
        JOIN gold.dim_tienda d  ON d.tienda_key = f.tienda_key
        JOIN #td_ver r          ON r.tienda_id = d.tienda_id AND r.es_actual = 1
        JOIN gold.dim_tienda va ON va.tienda_id = r.tienda_id AND va.valido_desde = r.valido_desde
        WHERE NOT EXISTS (SELECT 1 FROM #td_ver s WHERE s.tienda_id = d.tienda_id AND s.valido_desde = d.valido_desde);
        SET @upd += @@ROWCOUNT;
        DELETE d FROM gold.dim_tienda d
        WHERE d.tienda_key <> -1
          AND NOT EXISTS (SELECT 1 FROM #td_ver s WHERE s.tienda_id = d.tienda_id AND s.valido_desde = d.valido_desde)
          AND NOT EXISTS (SELECT 1 FROM gold.fact_ventas f WHERE f.tienda_key = d.tienda_key)
          AND NOT EXISTS (SELECT 1 FROM gold.fact_ventas_tienda_mes f WHERE f.tienda_key = d.tienda_key)
          AND NOT EXISTS (SELECT 1 FROM gold.fact_segmento_tienda f WHERE f.tienda_key = d.tienda_key)
          AND NOT EXISTS (SELECT 1 FROM gold.fact_riesgo_tienda f WHERE f.tienda_key = d.tienda_key);
        SET @obs = @@ROWCOUNT;
        IF @obs + @upd > 0
        BEGIN
            SET @msg = CONCAT(N'Versiones de tienda obsoletas borradas: ', @obs, N'; filas de minería re-apuntadas: ', @upd);
            UPDATE control.ejecucion_paso SET mensaje = CONCAT(mensaje + N' · ', @msg)
            WHERE paso_id = (SELECT MAX(paso_id) FROM control.ejecucion_paso WHERE lote_id = @lote_id);
        END;

        /* ============ 10. fact_poblacion_condado (instantánea anual al 1 de julio) ============ */
        SELECT @inicio = SYSDATETIME(), @objeto = N'gold.fact_poblacion_condado';
        DELETE FROM @acciones;
        MERGE gold.fact_poblacion_condado AS t
        USING (SELECT c.condado_key, p.anio * 10000 + 701 AS fecha_key, p.poblacion, p.nacimientos, p.defunciones, p.migracion_neta
               FROM silver.poblacion_condado p JOIN gold.dim_condado c ON c.condado_fips = p.condado_fips) AS s
        ON t.condado_key = s.condado_key AND t.fecha_key = s.fecha_key
        WHEN MATCHED AND EXISTS (SELECT s.poblacion, s.nacimientos, s.defunciones, s.migracion_neta
                                 EXCEPT SELECT t.poblacion, t.nacimientos, t.defunciones, t.migracion_neta) THEN
            UPDATE SET poblacion = s.poblacion, nacimientos = s.nacimientos, defunciones = s.defunciones,
                       migracion_neta = s.migracion_neta, lote_id = @lote_id
        WHEN NOT MATCHED BY TARGET THEN
            INSERT (condado_key, fecha_key, poblacion, nacimientos, defunciones, migracion_neta, lote_id)
            VALUES (s.condado_key, s.fecha_key, s.poblacion, s.nacimientos, s.defunciones, s.migracion_neta, @lote_id)
        WHEN NOT MATCHED BY SOURCE THEN DELETE
        OUTPUT $action INTO @acciones;
        SELECT @ins = COUNT(CASE WHEN accion = N'INSERT' THEN 1 END), @upd = COUNT(CASE WHEN accion = N'UPDATE' THEN 1 END) FROM @acciones;
        EXEC control.usp_registrar_paso @lote_id, 'ORO', @proc, @objeto, @inicio, @filas_insertadas = @ins, @filas_actualizadas = @upd;

        /* ============ 11. Cifras de control PLATA->ORO e integridad ============ */
        DECLARE @l_origen DECIMAL(19,2), @l_dest DECIMAL(19,2);
        SELECT @n_origen = COUNT(*), @m_origen = SUM(CONVERT(DECIMAL(19,2), venta_usd)), @l_origen = SUM(CONVERT(DECIMAL(19,2), litros))
        FROM silver.ventas;
        SELECT @n_dest = COUNT(*), @m_dest = SUM(CONVERT(DECIMAL(19,2), venta_usd)), @l_dest = SUM(CONVERT(DECIMAL(19,2), litros))
        FROM gold.fact_ventas;
        EXEC control.usp_registrar_cifra @lote_id, 'PLATA->ORO', N'fact_ventas (importe USD)', @n_origen, 0, @n_dest,
             @suma_origen = @m_origen, @suma_rechazada = 0, @suma_destino = @m_dest;
        EXEC control.usp_registrar_cifra @lote_id, 'PLATA->ORO', N'fact_ventas (litros)', @n_origen, 0, @n_dest,
             @suma_origen = @l_origen, @suma_rechazada = 0, @suma_destino = @l_dest;
        IF @n_origen <> @n_dest OR @m_origen <> @m_dest OR @l_origen <> @l_dest
            THROW 50031, N'Las cifras de control de fact_ventas no cuadran entre Plata y Oro.', 1;

        SELECT @n_dest = COUNT(*), @m_dest = SUM(CONVERT(DECIMAL(19,2), venta_usd)) FROM gold.fact_ventas_tienda_mes;
        EXEC control.usp_registrar_cifra @lote_id, 'PLATA->ORO', N'fact_ventas_tienda_mes (importe USD)', @n_dest, 0, @n_dest,
             @suma_origen = @m_origen, @suma_rechazada = 0, @suma_destino = @m_dest;
        IF @m_origen <> @m_dest
            THROW 50032, N'El importe de fact_ventas_tienda_mes no cuadra con Plata.', 1;

        SELECT @n_origen = COUNT(*), @m_origen = SUM(CONVERT(DECIMAL(19,2), poblacion)) FROM silver.poblacion_condado;
        SELECT @n_dest = COUNT(*), @m_dest = SUM(CONVERT(DECIMAL(19,2), poblacion)) FROM gold.fact_poblacion_condado;
        EXEC control.usp_registrar_cifra @lote_id, 'PLATA->ORO', N'fact_poblacion_condado (población)', @n_origen, 0, @n_dest,
             @suma_origen = @m_origen, @suma_rechazada = 0, @suma_destino = @m_dest;
        IF @n_origen <> @n_dest OR @m_origen <> @m_dest
            THROW 50033, N'La población no cuadra entre Plata y Oro.', 1;

        -- claves de negocio: toda clave de Plata tiene su versión vigente en la dimensión
        SET @inicio = SYSDATETIME();
        DECLARE @k_origen BIGINT, @k_dest BIGINT;
        SELECT @k_origen = COUNT(*), @k_dest = COUNT(d.tienda_id)
        FROM (SELECT DISTINCT tienda_id FROM silver.ventas) s
        LEFT JOIN gold.dim_tienda d ON d.tienda_id = s.tienda_id AND d.es_actual = 1;
        EXEC control.usp_registrar_cifra @lote_id, 'PLATA->ORO', N'dim_tienda (claves de negocio)', @k_origen, 0, @k_dest;
        SELECT @k_origen = COUNT(*), @k_dest = COUNT(d.producto_id)
        FROM (SELECT DISTINCT producto_id FROM silver.ventas) s
        LEFT JOIN gold.dim_producto d ON d.producto_id = s.producto_id AND d.es_actual = 1;
        EXEC control.usp_registrar_cifra @lote_id, 'PLATA->ORO', N'dim_producto (claves de negocio)', @k_origen, 0, @k_dest;
        SELECT @k_origen = COUNT(*), @k_dest = COUNT(d.proveedor_id)
        FROM (SELECT DISTINCT proveedor_id FROM silver.ventas WHERE proveedor_id IS NOT NULL AND proveedor IS NOT NULL) s
        LEFT JOIN gold.dim_proveedor d ON d.proveedor_id = s.proveedor_id AND d.es_actual = 1;
        EXEC control.usp_registrar_cifra @lote_id, 'PLATA->ORO', N'dim_proveedor (claves de negocio)', @k_origen, 0, @k_dest;
        SELECT @k_origen = COUNT(*), @k_dest = COUNT(d.categoria_codigo)
        FROM (SELECT DISTINCT categoria_codigo FROM silver.ventas) s
        LEFT JOIN gold.dim_categoria d ON d.categoria_codigo = s.categoria_codigo;
        EXEC control.usp_registrar_cifra @lote_id, 'PLATA->ORO', N'dim_categoria (claves de negocio)', @k_origen, 0, @k_dest;
        IF EXISTS (SELECT 1 FROM control.cifra_control WHERE lote_id = @lote_id AND tramo = 'PLATA->ORO'
                   AND entidad LIKE N'dim[_]%' AND diferencia_filas <> 0)
            THROW 50034, N'Hay claves de negocio de Plata sin versión vigente en su dimensión de Oro.', 1;

        -- integridad: líneas que apuntan al miembro desconocido (-1) de cada dimensión
        SELECT @leidas = COUNT(*),
               @msg = CONCAT(N'Líneas con miembro -1 · tienda: ', SUM(CASE WHEN tienda_key = -1 THEN 1 ELSE 0 END),
                             N'; producto: ', SUM(CASE WHEN producto_key = -1 THEN 1 ELSE 0 END),
                             N'; proveedor: ', SUM(CASE WHEN proveedor_key = -1 THEN 1 ELSE 0 END),
                             N'; categoría: ', SUM(CASE WHEN categoria_key = -1 THEN 1 ELSE 0 END),
                             N'; geografía: ', SUM(CASE WHEN geografia_key = -1 THEN 1 ELSE 0 END)),
               @del = SUM(CASE WHEN tienda_key = -1 OR producto_key = -1 OR proveedor_key = -1
                                 OR categoria_key = -1 OR geografia_key = -1 THEN 1 ELSE 0 END)
        FROM gold.fact_ventas;
        EXEC control.usp_registrar_paso @lote_id, 'ORO', @proc, N'integridad fact_ventas (miembros -1)', @inicio,
             @filas_leidas = @leidas, @filas_rechazadas = @del, @mensaje = @msg;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC control.usp_registrar_error @lote_id;
        SET @msg = ERROR_MESSAGE();
        EXEC control.usp_registrar_paso @lote_id, 'ORO', @proc, @objeto, @inicio, @estado = 'FALLIDO', @mensaje = @msg;
        THROW;
    END CATCH;
END;
GO
PRINT N'Procedimiento de Oro listo.';
GO

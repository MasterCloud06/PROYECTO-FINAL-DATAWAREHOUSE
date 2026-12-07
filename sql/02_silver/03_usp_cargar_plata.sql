/* =====================================================================
   ÁMBAR · INF432 · 02_silver/03_usp_cargar_plata.sql
   Un único procedimiento lleva Bronce → Plata (requisito R3):
     1. TIENDAS    registro oficial: tipos, ceros a la izquierda, WKT → lat/lon
     2. PRODUCTOS  catálogo JSON: OPENJSON, tipos, una fila por item_no
     3. CENSO      filtro de alcance (Iowa), despivoteo condado × año
     4. VENTAS     duplicados exactos, validaciones, clave de línea,
                   imputación de dirección, litros recalculados, textos
   Cada fila descartada queda en control.rechazo (con la fila original en
   JSON) y cada corrección se cuenta en control.bitacora_transformacion.
   Cifras de control BRONCE->PLATA: origen = rechazadas + filtradas + destino
   (filas y montos); si no cuadran, el lote falla y se revierte.
   Re-ejecutable: recarga completa dentro de una sola transacción.
   ===================================================================== */
USE DW_AMBAR;
GO

/* Texto estándar: TRIM, sin tabuladores ni espacios duros, espacios simples y MAYÚSCULAS; vacío → NULL. */
CREATE OR ALTER FUNCTION silver.fn_texto (@s NVARCHAR(400))
RETURNS NVARCHAR(400)
AS
BEGIN
    DECLARE @r NVARCHAR(400) = UPPER(LTRIM(RTRIM(REPLACE(REPLACE(@s, NCHAR(9), N' '), NCHAR(160), N' '))));
    -- colapsa cualquier racha de espacios: ' ' → ' ¶', '¶ ' → '', '¶' → '' (comparación binaria)
    SET @r = REPLACE(REPLACE(REPLACE(@r COLLATE Latin1_General_BIN2, N' ', N' ' + NCHAR(1)),
                             NCHAR(1) + N' ', N''), NCHAR(1), N'');
    RETURN NULLIF(@r, N'');
END;
GO

/* Dirección estándar: texto estándar, sin puntos ni comas y con sufijos abreviados como USPS Pub. 28. */
CREATE OR ALTER FUNCTION silver.fn_direccion (@s NVARCHAR(400))
RETURNS NVARCHAR(400)
AS
BEGIN
    DECLARE @r NVARCHAR(400) = N' ' + silver.fn_texto(REPLACE(REPLACE(@s, N'.', N' '), N',', N' ')) + N' ';
    SET @r = REPLACE(@r, N' STREET ',    N' ST ');
    SET @r = REPLACE(@r, N' AVENUE ',    N' AVE ');
    SET @r = REPLACE(@r, N' COURT ',     N' CT ');
    SET @r = REPLACE(@r, N' DRIVE ',     N' DR ');
    SET @r = REPLACE(@r, N' ROAD ',      N' RD ');
    SET @r = REPLACE(@r, N' BOULEVARD ', N' BLVD ');
    SET @r = REPLACE(@r, N' HIGHWAY ',   N' HWY ');
    SET @r = REPLACE(@r, N' LANE ',      N' LN ');
    SET @r = REPLACE(@r, N' PLACE ',     N' PL ');
    SET @r = REPLACE(@r, N' PARKWAY ',   N' PKWY ');
    SET @r = REPLACE(@r, N' SUITE ',     N' STE ');
    RETURN NULLIF(LTRIM(RTRIM(@r)), N'');
END;
GO

CREATE OR ALTER PROCEDURE silver.usp_cargar_plata
    @lote_id INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @proc NVARCHAR(128) = N'silver.usp_cargar_plata', @objeto NVARCHAR(128) = N'silver.*',
            @inicio DATETIME2(3) = SYSDATETIME(),
            @n_origen BIGINT, @n_rech BIGINT, @n_filtr BIGINT, @n_dest BIGINT,
            @m_origen DECIMAL(19,2), @m_rech DECIMAL(19,2), @m_dest DECIMAL(19,2), @msg NVARCHAR(4000);

    BEGIN TRY
        IF NOT EXISTS (SELECT 1 FROM bronze.iowa_ventas)
            THROW 50020, N'La capa Bronce está vacía: ejecute antes bronze.usp_cargar_bronce.', 1;

        BEGIN TRANSACTION;
        TRUNCATE TABLE silver.ventas;
        TRUNCATE TABLE silver.productos;
        TRUNCATE TABLE silver.tiendas;
        TRUNCATE TABLE silver.poblacion_condado;

        /* =============================================================
           1. TIENDAS (registro oficial de licencias, todo Iowa)
           ============================================================= */
        SELECT @inicio = SYSDATETIME(), @objeto = N'silver.tiendas';

        SELECT b.bronze_id, b.archivo_id, b.store,
               TRY_CONVERT(INT, LTRIM(RTRIM(b.store))) AS tienda_id,
               COUNT(*) OVER (PARTITION BY TRY_CONVERT(INT, LTRIM(RTRIM(b.store)))) AS repeticiones
        INTO #t
        FROM bronze.iowa_tiendas b;

        INSERT INTO control.rechazo (lote_id, entidad, regla_id, archivo_origen, fila_origen, clave_origen, valor_observado, registro_json)
        SELECT @lote_id, N'TIENDAS', 'T-REC-01', a.ruta_relativa, t.bronze_id, t.store,
               CASE WHEN t.tienda_id IS NULL THEN N'No numérico o vacío' ELSE CONCAT(N'Repetido ', t.repeticiones, N' veces') END,
               (SELECT x.* FROM bronze.iowa_tiendas x WHERE x.bronze_id = t.bronze_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES)
        FROM #t t JOIN control.archivo_fuente a ON a.archivo_id = t.archivo_id
        WHERE t.tienda_id IS NULL OR t.repeticiones > 1;
        SET @n_rech = @@ROWCOUNT;

        INSERT INTO silver.tiendas (tienda_id, tienda_codigo_fuente, nombre_tienda, estado_licencia, direccion, ciudad, estado_us,
                                    codigo_postal, latitud, longitud, fecha_reporte, bronze_id, archivo_id, lote_id)
        SELECT t.tienda_id, LEFT(LTRIM(RTRIM(b.store)), 10), ISNULL(silver.fn_texto(b.name), N'SIN NOMBRE'),
               LEFT(silver.fn_texto(b.store_status), 1),
               ISNULL(eqd.valor_estandar, d.direccion), ISNULL(eqc.valor_estandar, d.ciudad),
               LEFT(silver.fn_texto(b.state), 2), LEFT(LTRIM(RTRIM(b.zip_code)), 5),
               CASE WHEN g.lat BETWEEN -90 AND 90 THEN CONVERT(DECIMAL(9,6), g.lat) END,
               CASE WHEN g.lon BETWEEN -180 AND 180 THEN CONVERT(DECIMAL(9,6), g.lon) END,
               TRY_CONVERT(DATE, LTRIM(RTRIM(b.report_date)), 23), b.bronze_id, b.archivo_id, @lote_id
        FROM #t t
        JOIN bronze.iowa_tiendas b ON b.bronze_id = t.bronze_id
        CROSS APPLY (SELECT silver.fn_direccion(b.address) AS direccion, silver.fn_texto(b.city) AS ciudad) d
        -- WKT: POINT(longitud latitud)
        CROSS APPLY (SELECT NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(UPPER(b.store_address), N'POINT(', N''), N')', N''))), N'') AS xy) p
        CROSS APPLY (SELECT TRY_CONVERT(DECIMAL(12,8), LEFT(p.xy, CHARINDEX(N' ', p.xy + N' ') - 1)) AS lon,
                            TRY_CONVERT(DECIMAL(12,8), LTRIM(SUBSTRING(p.xy, CHARINDEX(N' ', p.xy + N' ') + 1, 60))) AS lat) g
        LEFT JOIN silver.ref_equivalencia eqd ON eqd.dominio = 'DIRECCION' AND eqd.valor_origen = d.direccion
        LEFT JOIN silver.ref_equivalencia eqc ON eqc.dominio = 'CIUDAD' AND eqc.valor_origen = d.ciudad
        WHERE t.tienda_id IS NOT NULL AND t.repeticiones = 1;
        SET @n_dest = @@ROWCOUNT;

        INSERT INTO control.bitacora_transformacion (lote_id, entidad, regla_id, filas_afectadas, detalle)
        SELECT @lote_id, N'TIENDAS', r.regla_id, r.n, r.detalle
        FROM (SELECT SUM(CASE WHEN s.tienda_codigo_fuente LIKE '0%' THEN 1 ELSE 0 END) AS ceros,
                     SUM(CASE WHEN s.latitud IS NOT NULL THEN 1 ELSE 0 END) AS con_punto,
                     SUM(CASE WHEN s.latitud IS NULL THEN 1 ELSE 0 END) AS sin_punto,
                     COUNT(*) AS total
              FROM silver.tiendas s) a
        CROSS APPLY (VALUES
            ('T-COR-01', a.ceros,     N'Números de tienda con ceros a la izquierda convertidos a entero.'),
            ('T-COR-02', a.con_punto, CONCAT(N'Coordenadas extraídas del WKT; sin ubicación válida: ', a.sin_punto, N'.')),
            ('T-COR-03', a.total,     N'Nombre, dirección y ciudad en MAYÚSCULAS con espacios simples y sufijos USPS.')
        ) r (regla_id, n, detalle);

        SELECT @n_origen = COUNT(*) FROM bronze.iowa_tiendas;
        EXEC control.usp_registrar_cifra @lote_id, 'BRONCE->PLATA', N'TIENDAS', @n_origen, @n_rech, @n_dest;
        IF @n_origen <> @n_rech + @n_dest
            THROW 50021, N'Las cifras de control de TIENDAS no cuadran entre Bronce y Plata.', 1;
        EXEC control.usp_registrar_paso @lote_id, 'PLATA', @proc, @objeto, @inicio,
             @filas_leidas = @n_origen, @filas_insertadas = @n_dest, @filas_rechazadas = @n_rech;

        /* =============================================================
           2. PRODUCTOS (catálogo oficial en JSON Lines)
           ============================================================= */
        SELECT @inicio = SYSDATETIME(), @objeto = N'silver.productos';

        SELECT b.bronze_id, b.archivo_id, ISJSON(b.documento_json) AS es_json, j.*
        INTO #p
        FROM bronze.iowa_productos_json b
        OUTER APPLY OPENJSON(CASE WHEN ISJSON(b.documento_json) = 1 THEN b.documento_json END)
             WITH (item_no NVARCHAR(20) '$.item_no', category_name NVARCHAR(100) '$.category_name',
                   im_desc NVARCHAR(300) '$.im_desc', vendor_no NVARCHAR(20) '$.vendor_no',
                   vendor_name NVARCHAR(200) '$.vendor_name', bottle_volume_ml NVARCHAR(30) '$.bottle_volume_ml',
                   pack NVARCHAR(20) '$.pack', inner_pack NVARCHAR(20) '$.inner_pack', age NVARCHAR(20) '$.age',
                   proof NVARCHAR(20) '$.proof', list_on NVARCHAR(30) '$.list_on', upc NVARCHAR(30) '$.upc',
                   scc NVARCHAR(30) '$.scc', state_bottle_cost NVARCHAR(30) '$.state_bottle_cost',
                   state_case_cost NVARCHAR(30) '$.state_case_cost', state_bottle_retail NVARCHAR(30) '$.state_bottle_retail',
                   report_as_of NVARCHAR(30) '$.report_as_of') j;

        SELECT p.bronze_id,
               ROW_NUMBER() OVER (PARTITION BY LTRIM(RTRIM(p.item_no))
                                  ORDER BY CASE WHEN UPPER(p.category_name) LIKE N'TEMPORARY%' THEN 1 ELSE 0 END,
                                           TRY_CONVERT(DATE, p.list_on, 23) DESC, p.category_name, p.bronze_id) AS rn
        INTO #p_rank
        FROM #p p
        WHERE p.es_json = 1 AND NULLIF(LTRIM(RTRIM(p.item_no)), N'') IS NOT NULL;

        INSERT INTO control.rechazo (lote_id, entidad, regla_id, archivo_origen, fila_origen, clave_origen, valor_observado, registro_json)
        SELECT @lote_id, N'PRODUCTOS', CASE WHEN r.bronze_id IS NULL THEN 'P-REC-01' ELSE 'P-DUP-01' END,
               a.ruta_relativa, p.bronze_id, p.item_no,
               CASE WHEN r.bronze_id IS NULL THEN N'JSON inválido o sin item_no' ELSE CONCAT(N'Categoría descartada: ', p.category_name) END,
               b.documento_json
        FROM #p p
        JOIN bronze.iowa_productos_json b ON b.bronze_id = p.bronze_id
        JOIN control.archivo_fuente a ON a.archivo_id = p.archivo_id
        LEFT JOIN #p_rank r ON r.bronze_id = p.bronze_id
        WHERE r.bronze_id IS NULL OR r.rn > 1;
        SET @n_rech = @@ROWCOUNT;

        INSERT INTO silver.productos (producto_id, descripcion, categoria, proveedor_id, proveedor, volumen_ml, pack, inner_pack,
                                      edad_anios, graduacion_proof, fecha_alta, upc, scc, costo_botella, costo_caja,
                                      precio_botella, fecha_reporte, bronze_id, archivo_id, lote_id)
        SELECT LTRIM(RTRIM(p.item_no)), ISNULL(silver.fn_texto(p.im_desc), N'SIN DESCRIPCIÓN'), silver.fn_texto(p.category_name),
               TRY_CONVERT(INT, LTRIM(RTRIM(p.vendor_no))), silver.fn_texto(p.vendor_name),
               TRY_CONVERT(INT, TRY_CONVERT(DECIMAL(9,2), p.bottle_volume_ml)),
               TRY_CONVERT(SMALLINT, p.pack), TRY_CONVERT(SMALLINT, p.inner_pack),
               TRY_CONVERT(SMALLINT, TRY_CONVERT(DECIMAL(6,1), p.age)), TRY_CONVERT(DECIMAL(5,1), p.proof),
               TRY_CONVERT(DATE, p.list_on, 23), NULLIF(LTRIM(RTRIM(p.upc)), N''), NULLIF(LTRIM(RTRIM(p.scc)), N''),
               TRY_CONVERT(DECIMAL(10,2), p.state_bottle_cost), TRY_CONVERT(DECIMAL(10,2), p.state_case_cost),
               TRY_CONVERT(DECIMAL(10,2), p.state_bottle_retail), TRY_CONVERT(DATE, p.report_as_of, 23),
               p.bronze_id, p.archivo_id, @lote_id
        FROM #p p JOIN #p_rank r ON r.bronze_id = p.bronze_id AND r.rn = 1;
        SET @n_dest = @@ROWCOUNT;

        INSERT INTO control.bitacora_transformacion (lote_id, entidad, regla_id, filas_afectadas, detalle)
        SELECT @lote_id, N'PRODUCTOS', 'P-COR-01', @n_dest,
               CONCAT(N'Tipos convertidos y textos estandarizados; nombres de proveedor con espacios dobles: ',
                      (SELECT COUNT(*) FROM #p p JOIN #p_rank r ON r.bronze_id = p.bronze_id AND r.rn = 1
                       WHERE p.vendor_name LIKE N'%  %'), N'.');

        SELECT @n_origen = COUNT(*) FROM bronze.iowa_productos_json;
        EXEC control.usp_registrar_cifra @lote_id, 'BRONCE->PLATA', N'PRODUCTOS', @n_origen, @n_rech, @n_dest;
        IF @n_origen <> @n_rech + @n_dest
            THROW 50022, N'Las cifras de control de PRODUCTOS no cuadran entre Bronce y Plata.', 1;
        EXEC control.usp_registrar_paso @lote_id, 'PLATA', @proc, @objeto, @inicio,
             @filas_leidas = @n_origen, @filas_insertadas = @n_dest, @filas_rechazadas = @n_rech;

        /* =============================================================
           3. CENSO: condados de Iowa, de ancho (un año por columna) a largo
           ============================================================= */
        SELECT @inicio = SYSDATETIME(), @objeto = N'silver.poblacion_condado';

        SELECT c.bronze_id, c.archivo_id, LTRIM(RTRIM(c.STATE)) AS estado_fips, LTRIM(RTRIM(c.COUNTY)) AS cnty,
               c.CTYNAME, c.STNAME, a.anio, a.pob, a.cambio, a.nac, a.def, a.mig
        INTO #c
        FROM bronze.censo_poblacion c
        CROSS APPLY (VALUES (2020, c.POPESTIMATE2020, c.NPOPCHG2020, c.BIRTHS2020, c.DEATHS2020, c.NETMIG2020),
                            (2021, c.POPESTIMATE2021, c.NPOPCHG2021, c.BIRTHS2021, c.DEATHS2021, c.NETMIG2021),
                            (2022, c.POPESTIMATE2022, c.NPOPCHG2022, c.BIRTHS2022, c.DEATHS2022, c.NETMIG2022),
                            (2023, c.POPESTIMATE2023, c.NPOPCHG2023, c.BIRTHS2023, c.DEATHS2023, c.NETMIG2023),
                            (2024, c.POPESTIMATE2024, c.NPOPCHG2024, c.BIRTHS2024, c.DEATHS2024, c.NETMIG2024),
                            (2025, c.POPESTIMATE2025, c.NPOPCHG2025, c.BIRTHS2025, c.DEATHS2025, c.NETMIG2025)
                    ) a (anio, pob, cambio, nac, def, mig)
        WHERE LTRIM(RTRIM(c.SUMLEV)) = '050' AND LTRIM(RTRIM(c.STATE)) = '19';

        INSERT INTO control.rechazo (lote_id, entidad, regla_id, archivo_origen, fila_origen, clave_origen, valor_observado, registro_json)
        SELECT @lote_id, N'CENSO', 'C-REC-01', a.ruta_relativa, c.bronze_id, CONCAT(c.estado_fips, c.cnty, N'-', c.anio), c.pob, NULL
        FROM #c c JOIN control.archivo_fuente a ON a.archivo_id = c.archivo_id
        WHERE TRY_CONVERT(INT, c.pob) IS NULL;
        SET @n_rech = @@ROWCOUNT;

        INSERT INTO silver.poblacion_condado (condado_fips, anio, estado_fips, condado, estado, poblacion, cambio_poblacion,
                                              nacimientos, defunciones, migracion_neta, bronze_id, archivo_id, lote_id)
        SELECT CONCAT(c.estado_fips, c.cnty), c.anio, c.estado_fips,
               silver.fn_texto(CASE WHEN c.CTYNAME LIKE N'% County' THEN LEFT(c.CTYNAME, LEN(c.CTYNAME) - 7) ELSE c.CTYNAME END),
               silver.fn_texto(c.STNAME), TRY_CONVERT(INT, c.pob), TRY_CONVERT(INT, c.cambio), TRY_CONVERT(INT, c.nac),
               TRY_CONVERT(INT, c.def), TRY_CONVERT(INT, c.mig), c.bronze_id, c.archivo_id, @lote_id
        FROM #c c
        WHERE TRY_CONVERT(INT, c.pob) IS NOT NULL;
        SET @n_dest = @@ROWCOUNT;

        -- (a) filas del archivo: origen = filtradas por alcance + condados de Iowa
        SELECT @n_origen = COUNT(*),
               @n_filtr  = SUM(CASE WHEN LTRIM(RTRIM(SUMLEV)) = '050' AND LTRIM(RTRIM(STATE)) = '19' THEN 0 ELSE 1 END)
        FROM bronze.censo_poblacion;
        DECLARE @condados BIGINT = (SELECT COUNT(DISTINCT bronze_id) FROM #c);
        EXEC control.usp_registrar_cifra @lote_id, 'BRONCE->PLATA', N'CENSO (filas del archivo)', @n_origen, 0, @condados,
             @filas_filtradas = @n_filtr;
        -- (b) celdas condado-año: 99 condados × 6 años, con la suma de población
        SELECT @m_origen = SUM(TRY_CONVERT(DECIMAL(19,2), pob)) FROM #c;
        SELECT @m_dest = SUM(CONVERT(DECIMAL(19,2), poblacion)) FROM silver.poblacion_condado;
        DECLARE @celdas BIGINT = (SELECT COUNT(*) FROM #c);
        EXEC control.usp_registrar_cifra @lote_id, 'BRONCE->PLATA', N'CENSO (condado-año, población)', @celdas, @n_rech, @n_dest,
             @suma_origen = @m_origen, @suma_rechazada = 0, @suma_destino = @m_dest;
        IF @n_origen <> @n_filtr + @condados OR @celdas <> @n_rech + @n_dest OR @m_origen <> @m_dest
            THROW 50023, N'Las cifras de control del CENSO no cuadran entre Bronce y Plata.', 1;

        INSERT INTO control.bitacora_transformacion (lote_id, entidad, regla_id, filas_afectadas, detalle)
        VALUES (@lote_id, N'CENSO', 'C-FIL-01', @n_filtr, N'Filas fuera de alcance: otros estados y totales estatales.'),
               (@lote_id, N'CENSO', 'C-COR-01', @n_dest, CONCAT(@condados, N' condados × 6 años despivotados; FIPS = STATE + COUNTY.'));
        EXEC control.usp_registrar_paso @lote_id, 'PLATA', @proc, @objeto, @inicio,
             @filas_leidas = @n_origen, @filas_insertadas = @n_dest, @filas_rechazadas = @n_rech,
             @monto_origen = @m_origen, @monto_destino = @m_dest,
             @mensaje = N'monto = población total (suma de celdas condado-año)';

        /* =============================================================
           4. VENTAS
           ============================================================= */
        SELECT @inicio = SYSDATETIME(), @objeto = N'silver.ventas';

        -- 4.1 Lectura tipada + número de aparición de cada fila idéntica (huella SHA-256 de las 23 columnas)
        SELECT b.bronze_id, b.archivo_id,
               ROW_NUMBER() OVER (
                   PARTITION BY HASHBYTES('SHA2_256', CONCAT_WS(N'|',
                       ISNULL(b.invoice_id, N''), ISNULL(b.ordered_on, N''), ISNULL(b.store_no, N''), ISNULL(b.store_name, N''),
                       ISNULL(b.store_address, N''), ISNULL(b.store_city, N''), ISNULL(b.store_zip_code, N''),
                       ISNULL(b.county_fips_code, N''), ISNULL(b.county_name, N''), ISNULL(b.category_code, N''),
                       ISNULL(b.category_name, N''), ISNULL(b.vendor_number, N''), ISNULL(b.vendor_name, N''),
                       ISNULL(b.item_no, N''), ISNULL(b.im_desc, N''), ISNULL(b.pack, N''), ISNULL(b.bottle_volume_ml, N''),
                       ISNULL(b.state_bottle_cost, N''), ISNULL(b.state_bottle_retail, N''), ISNULL(b.sales_bottles, N''),
                       ISNULL(b.sales_dollars, N''), ISNULL(b.sales_liters, N''), ISNULL(b.sales_gallons, N'')))
                   ORDER BY b.bronze_id) AS aparicion,
               i.inv AS invoice_id,
               CASE WHEN i.inv LIKE N'INV-' + REPLICATE(N'[0-9]', 11) OR i.inv LIKE N'RINV-' + REPLICATE(N'[0-9]', 11) THEN 'A'
                    WHEN (i.inv LIKE N'INV-[0-9]%'  AND LEN(i.inv) <= 11 AND SUBSTRING(i.inv, 5, 20) NOT LIKE N'%[^0-9]%')
                      OR (i.inv LIKE N'RINV-[0-9]%' AND LEN(i.inv) <= 12 AND SUBSTRING(i.inv, 6, 20) NOT LIKE N'%[^0-9]%') THEN 'N'
               END AS formato_txt,
               CONVERT(BIT, CASE WHEN i.inv LIKE N'RINV-%' THEN 1 ELSE 0 END) AS es_devolucion,
               b.ordered_on AS fecha_txt,
               TRY_CONVERT(DATE, LTRIM(RTRIM(b.ordered_on)), 23) AS fecha,
               b.store_no, TRY_CONVERT(INT, LTRIM(RTRIM(b.store_no))) AS tienda_id,
               b.store_name, b.store_address, b.store_city, b.store_zip_code, b.county_fips_code, b.county_name,
               NULLIF(LTRIM(RTRIM(b.category_code)), N'') AS categoria_codigo, b.category_name,
               b.vendor_number, TRY_CONVERT(INT, LTRIM(RTRIM(b.vendor_number))) AS proveedor_id, b.vendor_name,
               NULLIF(LTRIM(RTRIM(b.item_no)), N'') AS producto_id, b.im_desc,
               b.pack AS pack_txt, TRY_CONVERT(SMALLINT, TRY_CONVERT(DECIMAL(9,2), b.pack)) AS pack,
               b.bottle_volume_ml AS volumen_txt, TRY_CONVERT(INT, TRY_CONVERT(DECIMAL(9,2), b.bottle_volume_ml)) AS volumen_ml,
               TRY_CONVERT(DECIMAL(10,2), b.state_bottle_cost) AS costo_botella,
               TRY_CONVERT(DECIMAL(10,2), b.state_bottle_retail) AS precio_botella,
               b.sales_bottles AS botellas_txt, TRY_CONVERT(INT, b.sales_bottles) AS botellas,
               b.sales_dollars AS venta_txt, TRY_CONVERT(DECIMAL(12,2), b.sales_dollars) AS venta_usd,
               TRY_CONVERT(DECIMAL(12,3), b.sales_liters) AS litros_fuente,
               CONVERT(VARCHAR(10), NULL) AS motivo
        INTO #v
        FROM bronze.iowa_ventas b
        CROSS APPLY (SELECT LTRIM(RTRIM(b.invoice_id)) AS inv) i;

        -- 4.2 Reglas en orden: cada fila queda con la primera regla que incumple
        UPDATE #v SET motivo = 'V-DUP-01' WHERE aparicion > 1;
        UPDATE #v SET motivo = 'V-REC-06' WHERE motivo IS NULL AND formato_txt IS NULL;
        UPDATE v SET motivo = 'V-REC-01'
        FROM #v v JOIN control.archivo_fuente a ON a.archivo_id = v.archivo_id
        WHERE v.motivo IS NULL AND (v.fecha IS NULL OR v.fecha > a.fecha_extraccion);
        UPDATE #v SET motivo = 'V-REC-02' WHERE motivo IS NULL AND tienda_id IS NULL;
        UPDATE #v SET motivo = 'V-REC-03'
        WHERE motivo IS NULL AND (producto_id IS NULL OR categoria_codigo IS NULL
                                  OR NULLIF(LTRIM(RTRIM(im_desc)), N'') IS NULL OR NULLIF(LTRIM(RTRIM(category_name)), N'') IS NULL);
        UPDATE #v SET motivo = 'V-REC-04'
        WHERE motivo IS NULL AND (botellas IS NULL OR venta_usd IS NULL OR botellas = 0 OR venta_usd = 0
                                  OR SIGN(botellas) <> SIGN(venta_usd)
                                  OR (es_devolucion = 1 AND botellas > 0) OR (es_devolucion = 0 AND botellas < 0));
        UPDATE #v SET motivo = 'V-REC-05' WHERE motivo IS NULL AND (volumen_ml IS NULL OR volumen_ml <= 0 OR pack IS NULL OR pack <= 0);

        INSERT INTO control.rechazo (lote_id, entidad, regla_id, archivo_origen, fila_origen, clave_origen, valor_observado, monto, registro_json)
        SELECT @lote_id, N'VENTAS', v.motivo, a.ruta_relativa, v.bronze_id, v.invoice_id,
               CASE v.motivo
                    WHEN 'V-DUP-01' THEN CONCAT(N'Copia n.º ', v.aparicion, N' de la fila')
                    WHEN 'V-REC-06' THEN v.invoice_id
                    WHEN 'V-REC-01' THEN v.fecha_txt
                    WHEN 'V-REC-02' THEN v.store_no
                    WHEN 'V-REC-03' THEN CONCAT(N'item=', v.producto_id, N' | categoría=', v.categoria_codigo)
                    WHEN 'V-REC-04' THEN CONCAT(v.botellas_txt, N' botellas | ', v.venta_txt, N' USD')
                    WHEN 'V-REC-05' THEN CONCAT(v.volumen_txt, N' ml | pack ', v.pack_txt)
               END,
               v.venta_usd,
               (SELECT x.* FROM bronze.iowa_ventas x WHERE x.bronze_id = v.bronze_id FOR JSON PATH, WITHOUT_ARRAY_WRAPPER, INCLUDE_NULL_VALUES)
        FROM #v v JOIN control.archivo_fuente a ON a.archivo_id = v.archivo_id
        WHERE v.motivo IS NOT NULL;

        -- 4.3 Nombre de categoría único por código (V-COR-06): el más frecuente; empate, el más largo
        SELECT x.categoria_codigo, x.categoria
        INTO #cat
        FROM (SELECT v.categoria_codigo, silver.fn_texto(v.category_name) AS categoria,
                     ROW_NUMBER() OVER (PARTITION BY v.categoria_codigo
                                        ORDER BY COUNT(*) DESC, LEN(silver.fn_texto(v.category_name)) DESC,
                                                 silver.fn_texto(v.category_name)) AS rn
              FROM #v v WHERE v.motivo IS NULL
              GROUP BY v.categoria_codigo, silver.fn_texto(v.category_name)) x
        WHERE x.rn = 1;

        -- 4.4 Imputación de dirección vacía (V-COR-03): línea anterior más cercana de la tienda; si no hay, la siguiente
        CREATE INDEX IX_v_tienda_fecha ON #v (tienda_id, fecha) INCLUDE (store_address, motivo);
        SELECT v.bronze_id,
               COALESCE(ant.bronze_id, sig.bronze_id) AS bronze_id_fuente,
               CASE WHEN ant.bronze_id IS NOT NULL THEN 'ANTERIOR' WHEN sig.bronze_id IS NOT NULL THEN 'SIGUIENTE' ELSE 'REGISTRO' END AS origen
        INTO #imp
        FROM #v v
        OUTER APPLY (SELECT TOP (1) x.bronze_id FROM #v x
                     WHERE x.tienda_id = v.tienda_id AND x.motivo IS NULL AND x.store_address IS NOT NULL AND x.fecha <= v.fecha
                     ORDER BY x.fecha DESC, x.bronze_id DESC) ant
        OUTER APPLY (SELECT TOP (1) x.bronze_id FROM #v x
                     WHERE x.tienda_id = v.tienda_id AND x.motivo IS NULL AND x.store_address IS NOT NULL AND x.fecha > v.fecha
                     ORDER BY x.fecha, x.bronze_id) sig
        WHERE v.motivo IS NULL AND v.store_address IS NULL;

        -- 4.5 Filas válidas transformadas (con indicadores de cada corrección para la bitácora)
        ;WITH ok AS (
            SELECT v.*, ROW_NUMBER() OVER (PARTITION BY v.invoice_id, v.producto_id
                                           ORDER BY v.botellas, v.venta_usd, v.bronze_id) AS sec
            FROM #v v WHERE v.motivo IS NULL
        )
        SELECT CONVERT(VARCHAR(40), CASE ok.formato_txt WHEN 'A' THEN ok.invoice_id
                                         ELSE CONCAT(ok.invoice_id, '-', ok.producto_id, '-', ok.sec) END) AS linea_id,
               CONVERT(VARCHAR(20), CASE ok.formato_txt WHEN 'A' THEN LEFT(ok.invoice_id, LEN(ok.invoice_id) - 5)
                                         ELSE ok.invoice_id END) AS numero_factura,
               CONVERT(CHAR(1), CASE ok.formato_txt WHEN 'A' THEN 'A' ELSE 'N' END) AS formato_factura,
               ok.es_devolucion, ok.fecha, ok.tienda_id,
               COALESCE(silver.fn_texto(ok.store_name), st.nombre_tienda, N'SIN NOMBRE') AS nombre_tienda,
               ISNULL(eqd.valor_estandar, t.direccion) AS direccion,
               ISNULL(eqc.valor_estandar, t.ciudad) AS ciudad,
               t.codigo_postal, t.condado_fips, t.condado,
               ok.categoria_codigo, cat.categoria,
               COALESCE(ok.proveedor_id, pc.proveedor_id) AS proveedor_id,
               COALESCE(silver.fn_texto(ok.vendor_name), CASE WHEN ok.proveedor_id IS NULL THEN pc.proveedor END) AS proveedor,
               ok.producto_id, silver.fn_texto(ok.im_desc) AS descripcion, ok.pack, ok.volumen_ml,
               ok.costo_botella, ok.precio_botella, ok.botellas, ok.venta_usd,
               CONVERT(DECIMAL(12,3), ok.botellas * ok.volumen_ml / 1000.0) AS litros, ok.litros_fuente,
               ok.bronze_id, ok.archivo_id,
               -- indicadores para la bitácora
               CASE WHEN silver.fn_texto(ok.store_name) COLLATE Latin1_General_BIN2 <> LTRIM(RTRIM(ok.store_name)) COLLATE Latin1_General_BIN2
                      OR ISNULL(silver.fn_direccion(ok.store_address), N'') COLLATE Latin1_General_BIN2 <> ISNULL(LTRIM(RTRIM(ok.store_address)), N'') COLLATE Latin1_General_BIN2
                      OR ISNULL(silver.fn_texto(ok.vendor_name), N'') COLLATE Latin1_General_BIN2 <> ISNULL(LTRIM(RTRIM(ok.vendor_name)), N'') COLLATE Latin1_General_BIN2
                      OR silver.fn_texto(ok.im_desc) COLLATE Latin1_General_BIN2 <> LTRIM(RTRIM(ok.im_desc)) COLLATE Latin1_General_BIN2
                    THEN 1 ELSE 0 END AS f_texto,
               CASE WHEN eqd.valor_origen IS NOT NULL OR eqc.valor_origen IS NOT NULL THEN 1 ELSE 0 END AS f_equivalencia,
               CASE WHEN im.bronze_id IS NOT NULL THEN 1 ELSE 0 END AS f_imputada,
               im.origen AS origen_imputacion,
               CASE WHEN ok.litros_fuente IS NULL
                      OR ABS(ok.litros_fuente - ok.botellas * ok.volumen_ml / 1000.0) > 0.01 THEN 1 ELSE 0 END AS f_litros,
               CASE WHEN ok.store_no LIKE N'0%' OR ok.vendor_number LIKE N'0%' THEN 1 ELSE 0 END AS f_ceros,
               CASE WHEN silver.fn_texto(ok.category_name) COLLATE Latin1_General_BIN2 <> cat.categoria COLLATE Latin1_General_BIN2
                    THEN 1 ELSE 0 END AS f_categoria,
               CASE WHEN ok.proveedor_id IS NULL AND pc.proveedor_id IS NOT NULL THEN 1 ELSE 0 END AS f_proveedor,
               CASE WHEN ok.precio_botella IS NOT NULL
                     AND ABS(ok.venta_usd - ok.botellas * ok.precio_botella) > 0.01 THEN 1 ELSE 0 END AS a_precio,
               CASE WHEN DATEDIFF(DAY, '19000101', ok.fecha) % 7 >= 5 THEN 1 ELSE 0 END AS a_fin_semana,
               CASE WHEN pc.producto_id IS NULL THEN 1 ELSE 0 END AS a_sin_catalogo
        INTO #final
        FROM ok
        LEFT JOIN #imp im ON im.bronze_id = ok.bronze_id
        LEFT JOIN #v fu ON fu.bronze_id = im.bronze_id_fuente
        LEFT JOIN silver.tiendas st ON st.tienda_id = ok.tienda_id
        CROSS APPLY (SELECT silver.fn_direccion(COALESCE(ok.store_address, fu.store_address, st.direccion)) AS direccion,
                            silver.fn_texto(COALESCE(ok.store_city, fu.store_city, st.ciudad)) AS ciudad,
                            CONVERT(CHAR(5), LEFT(LTRIM(RTRIM(COALESCE(ok.store_zip_code, fu.store_zip_code, st.codigo_postal))), 5)) AS codigo_postal,
                            CONVERT(CHAR(5), LEFT(LTRIM(RTRIM(COALESCE(ok.county_fips_code, fu.county_fips_code))), 5)) AS condado_fips,
                            silver.fn_texto(COALESCE(ok.county_name, fu.county_name)) AS condado) t
        LEFT JOIN silver.ref_equivalencia eqd ON eqd.dominio = 'DIRECCION' AND eqd.valor_origen = t.direccion
        LEFT JOIN silver.ref_equivalencia eqc ON eqc.dominio = 'CIUDAD' AND eqc.valor_origen = t.ciudad
        LEFT JOIN #cat cat ON cat.categoria_codigo = ok.categoria_codigo
        LEFT JOIN silver.productos pc ON pc.producto_id = ok.producto_id;

        INSERT INTO silver.ventas (linea_id, numero_factura, formato_factura, es_devolucion, fecha, tienda_id, nombre_tienda,
                                   direccion, ciudad, codigo_postal, condado_fips, condado, categoria_codigo, categoria,
                                   proveedor_id, proveedor, producto_id, descripcion, pack, volumen_ml, costo_botella,
                                   precio_botella, botellas, venta_usd, litros, litros_fuente, bronze_id, archivo_id, lote_id)
        SELECT linea_id, numero_factura, formato_factura, es_devolucion, fecha, tienda_id, nombre_tienda,
               direccion, ciudad, codigo_postal, condado_fips, condado, categoria_codigo, categoria,
               proveedor_id, proveedor, producto_id, descripcion, pack, volumen_ml, costo_botella,
               precio_botella, botellas, venta_usd, litros, litros_fuente, bronze_id, archivo_id, @lote_id
        FROM #final;

        INSERT INTO control.bitacora_transformacion (lote_id, entidad, regla_id, filas_afectadas, detalle)
        SELECT @lote_id, N'VENTAS', r.regla_id, r.n, r.detalle
        FROM (SELECT SUM(f_texto) AS texto, SUM(f_equivalencia) AS equiv, SUM(f_imputada) AS imput,
                     SUM(CASE WHEN origen_imputacion = 'ANTERIOR' THEN 1 ELSE 0 END) AS imp_ant,
                     SUM(CASE WHEN origen_imputacion = 'SIGUIENTE' THEN 1 ELSE 0 END) AS imp_sig,
                     SUM(CASE WHEN origen_imputacion = 'REGISTRO' THEN 1 ELSE 0 END) AS imp_reg,
                     SUM(f_litros) AS litros, SUM(f_ceros) AS ceros, SUM(f_categoria) AS cat, SUM(f_proveedor) AS prov,
                     SUM(CONVERT(INT, es_devolucion)) AS dev, SUM(a_precio) AS precio, SUM(a_fin_semana) AS finde,
                     SUM(a_sin_catalogo) AS sin_cat,
                     COUNT(DISTINCT CASE WHEN a_sin_catalogo = 1 THEN producto_id END) AS prod_sin_cat,
                     SUM(CASE WHEN f_litros = 1 THEN litros_fuente END) AS lit_fuente,
                     SUM(CASE WHEN f_litros = 1 THEN litros END) AS lit_calc
              FROM #final) a
        CROSS APPLY (VALUES
            ('V-COR-01', a.texto,  N'Filas con algún texto corregido (espacios, puntuación o sufijos de dirección).'),
            ('V-COR-02', a.equiv,  N'Filas con ciudad o dirección reemplazada según silver.ref_equivalencia.'),
            ('V-COR-03', a.imput,  CONCAT(N'Direcciones imputadas: ', a.imp_ant, N' con la línea anterior, ', a.imp_sig,
                                          N' con la siguiente y ', a.imp_reg, N' con el registro de tiendas.')),
            ('V-COR-04', a.litros, CONCAT(N'Litros recalculados; publicado ', a.lit_fuente, N' L frente a ', a.lit_calc, N' L recalculados.')),
            ('V-COR-05', a.ceros,  N'Filas con número de tienda o proveedor con ceros a la izquierda.'),
            ('V-COR-06', a.cat,    N'Filas con nombre de categoría unificado por código.'),
            ('V-COR-07', a.prov,   N'Filas con proveedor imputado desde el catálogo.'),
            ('V-COR-08', a.dev,    N'Líneas de devolución (RINV) conservadas con signo negativo.'),
            ('V-ADV-01', a.precio, N'Importe distinto de botellas × precio publicado; se conserva el importe facturado.'),
            ('V-ADV-02', a.finde,  N'Pedidos en sábado o domingo (se conservan).'),
            ('V-ADV-03', a.sin_cat, CONCAT(N'Líneas de ', a.prod_sin_cat, N' productos que no están en el catálogo vigente.'))
        ) r (regla_id, n, detalle);

        -- 4.6 Cifras de control: filas, importe (USD) y botellas
        SELECT @n_origen = COUNT(*), @m_origen = SUM(TRY_CONVERT(DECIMAL(19,2), sales_dollars)) FROM bronze.iowa_ventas;
        SELECT @n_rech = COUNT(*), @m_rech = ISNULL(SUM(CONVERT(DECIMAL(19,2), venta_usd)), 0) FROM #v WHERE motivo IS NOT NULL;
        SELECT @n_dest = COUNT(*), @m_dest = SUM(CONVERT(DECIMAL(19,2), venta_usd)) FROM silver.ventas;
        EXEC control.usp_registrar_cifra @lote_id, 'BRONCE->PLATA', N'VENTAS (importe USD)', @n_origen, @n_rech, @n_dest,
             @suma_origen = @m_origen, @suma_rechazada = @m_rech, @suma_destino = @m_dest;
        IF @n_origen <> @n_rech + @n_dest OR @m_origen <> @m_rech + @m_dest
            THROW 50024, N'Las cifras de control de VENTAS no cuadran entre Bronce y Plata.', 1;

        DECLARE @b_origen DECIMAL(19,2), @b_rech DECIMAL(19,2), @b_dest DECIMAL(19,2);
        SELECT @b_origen = SUM(TRY_CONVERT(DECIMAL(19,2), sales_bottles)) FROM bronze.iowa_ventas;
        SELECT @b_rech = ISNULL(SUM(CONVERT(DECIMAL(19,2), botellas)), 0) FROM #v WHERE motivo IS NOT NULL;
        SELECT @b_dest = SUM(CONVERT(DECIMAL(19,2), botellas)) FROM silver.ventas;
        EXEC control.usp_registrar_cifra @lote_id, 'BRONCE->PLATA', N'VENTAS (botellas)', @n_origen, @n_rech, @n_dest,
             @suma_origen = @b_origen, @suma_rechazada = @b_rech, @suma_destino = @b_dest;
        IF @b_origen <> @b_rech + @b_dest
            THROW 50025, N'Las botellas no cuadran entre Bronce y Plata.', 1;

        EXEC control.usp_registrar_paso @lote_id, 'PLATA', @proc, @objeto, @inicio,
             @filas_leidas = @n_origen, @filas_insertadas = @n_dest, @filas_rechazadas = @n_rech,
             @monto_origen = @m_origen, @monto_destino = @m_dest;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        EXEC control.usp_registrar_error @lote_id;
        SET @msg = ERROR_MESSAGE();
        EXEC control.usp_registrar_paso @lote_id, 'PLATA', @proc, @objeto, @inicio, @estado = 'FALLIDO', @mensaje = @msg;
        THROW;
    END CATCH;
END;
GO
PRINT N'Procedimiento de Plata listo.';
GO

/* =====================================================================
   ÁMBAR · INF432 · 03_gold/06_diccionario.sql
   Diccionario de datos de la capa Oro: la descripción de cada tabla
   (con su grano y tipo de SCD) y de cada columna se guarda como propiedad
   extendida MS_Description, la misma que muestran SSMS y Power BI.
   gold.vw_diccionario_datos la publica junto con tipo, nulos, PK y FK.
   Falla (THROW 50040) si alguna columna de Oro queda sin describir.
   Re-ejecutable.
   ===================================================================== */
USE DW_AMBAR;
GO

DECLARE @d TABLE (tabla SYSNAME NOT NULL, columna SYSNAME NULL, descripcion NVARCHAR(1000) NOT NULL);

INSERT INTO @d (tabla, columna, descripcion) VALUES
/* ---- Columnas comunes (tabla = '*'): se aplican salvo que la tabla tenga una propia ---- */
('*', 'lote_id',          N'Lote de carga (control.lote_carga) que insertó o actualizó la fila por última vez; 0 = fila semilla.'),
('*', 'actualizado_en',   N'Fecha y hora de la última inserción o actualización de la fila.'),
('*', 'valido_desde',     N'SCD2: primer día de vigencia de la versión (primer día en que se observó en las ventas).'),
('*', 'valido_hasta',     N'SCD2: último día de vigencia de la versión; 9999-12-31 en la versión vigente.'),
('*', 'es_actual',        N'SCD2: 1 = versión vigente de la clave de negocio.'),
('*', 'version',          N'SCD2: número correlativo de la versión (1 = la más antigua).'),
('*', 'registrado_en',    N'Fecha y hora en que el notebook de minería escribió el resultado.'),
('*', 'modelo_key',       N'FK a gold.dim_modelo: modelo que produjo el resultado.'),
('*', 'serie_key',        N'FK a gold.dim_serie.'),
('*', 'metrica_key',      N'FK a gold.dim_metrica.'),
('*', 'segmento_key',     N'FK a gold.dim_segmento.'),
('*', 'nivel_riesgo_key', N'FK a gold.dim_nivel_riesgo, según el puntaje de riesgo del árbol de decisión.'),
('*', 'tienda_key',       N'FK a gold.dim_tienda (versión vigente de la tienda a la fecha de corte).'),
('*', 'fecha_corte_key',  N'FK a gold.dim_fecha: fecha de corte de las variables (AAAAMMDD).'),
('*', 'geografia_key',    N'FK a gold.dim_geografia.'),
('*', 'condado_key',      N'FK a gold.dim_condado.'),

/* ---- dim_fecha ---- */
('dim_fecha', NULL,             N'Calendario generado por gold.usp_generar_dim_fecha (2020-01-01 al 31-dic del año siguiente al último dato), con feriados estatales de Iowa. Grano: un día. SCD tipo 0.'),
('dim_fecha', 'fecha_key',      N'Clave del día con formato AAAAMMDD; -1 = fecha desconocida.'),
('dim_fecha', 'fecha',          N'Fecha calendario.'),
('dim_fecha', 'anio',           N'Año calendario.'),
('dim_fecha', 'semestre',       N'Semestre (1 o 2).'),
('dim_fecha', 'trimestre',      N'Trimestre (1 a 4).'),
('dim_fecha', 'mes',            N'Mes (1 a 12).'),
('dim_fecha', 'nombre_mes',     N'Nombre del mes en español.'),
('dim_fecha', 'mes_abrev',      N'Abreviatura del mes.'),
('dim_fecha', 'anio_mes',       N'Año y mes AAAA-MM (eje de los gráficos mensuales).'),
('dim_fecha', 'anio_trimestre', N'Año y trimestre AAAA-Tn.'),
('dim_fecha', 'dia',            N'Día del mes.'),
('dim_fecha', 'dia_semana',     N'Día de la semana: 1 = lunes … 7 = domingo.'),
('dim_fecha', 'nombre_dia',     N'Nombre del día en español.'),
('dim_fecha', 'es_fin_semana',  N'1 = sábado o domingo.'),
('dim_fecha', 'semana_iso',     N'Número de semana ISO 8601.'),
('dim_fecha', 'anio_iso',       N'Año ISO al que pertenece la semana.'),
('dim_fecha', 'inicio_semana',  N'Lunes de la semana: grano de la serie de pronóstico.'),
('dim_fecha', 'inicio_mes',     N'Primer día del mes.'),
('dim_fecha', 'dia_del_anio',   N'Día del año (1 a 366).'),
('dim_fecha', 'es_feriado',     N'1 = feriado estatal de Iowa observado (Iowa Code §1C.2; sábado → viernes, domingo → lunes).'),
('dim_fecha', 'nombre_feriado', N'Nombre del feriado; NULL si el día no es feriado.'),
('dim_fecha', 'es_dia_habil',   N'1 = lunes a viernes y no feriado.'),

/* ---- dim_condado ---- */
('dim_condado', NULL,               N'Condados de Iowa con su última población estimada (Censo de EE. UU., vintage 2025). Grano: un condado. SCD tipo 1.'),
('dim_condado', 'condado_key',      N'Clave sustituta (IDENTITY); -1 = condado desconocido.'),
('dim_condado', 'condado_fips',     N'Código FIPS de 5 dígitos (estado + condado): clave de negocio.'),
('dim_condado', 'condado',          N'Nombre del condado según el Censo.'),
('dim_condado', 'estado',           N'Estado (IA).'),
('dim_condado', 'poblacion_ultima', N'SCD1: población estimada del último año publicado.'),
('dim_condado', 'anio_poblacion',   N'Año de la población de poblacion_ultima.'),

/* ---- dim_geografia ---- */
('dim_geografia', NULL,            N'Ubicación declarada en las ventas: código postal, ciudad y condado. Grano: combinación código postal-ciudad-condado. SCD tipo 1.'),
('dim_geografia', 'geografia_key', N'Clave sustituta (IDENTITY); -1 = ubicación desconocida.'),
('dim_geografia', 'codigo_postal', N'Código postal (ZIP) de 5 dígitos.'),
('dim_geografia', 'ciudad',        N'Ciudad estandarizada (mayúsculas, equivalencias de silver.ref_equivalencia).'),
('dim_geografia', 'condado_fips',  N'FIPS del condado.'),
('dim_geografia', 'condado',       N'Nombre del condado.'),
('dim_geografia', 'estado',        N'Estado (IA).'),

/* ---- dim_categoria ---- */
('dim_categoria', NULL,               N'Categorías oficiales del Estado agrupadas en familias comerciales. Grano: un código de categoría. SCD tipo 1.'),
('dim_categoria', 'categoria_key',    N'Clave sustituta (IDENTITY); -1 = categoría desconocida.'),
('dim_categoria', 'categoria_codigo', N'Código oficial de la categoría: clave de negocio.'),
('dim_categoria', 'categoria',        N'SCD1: nombre más frecuente del código en las ventas, estandarizado.'),
('dim_categoria', 'familia',          N'Familia comercial (Whisky, Vodka, Ron, Tequila y mezcal…) asignada con silver.ref_familia_categoria.'),

/* ---- dim_proveedor ---- */
('dim_proveedor', NULL,            N'Proveedores (fabricantes o importadores) con historial de nombre. Grano: una versión de un proveedor. SCD tipo 2 sobre el nombre.'),
('dim_proveedor', 'proveedor_key', N'Clave sustituta de la versión (IDENTITY); -1 = proveedor desconocido.'),
('dim_proveedor', 'proveedor_id',  N'Número de proveedor del Estado (vendor_number): clave de negocio.'),
('dim_proveedor', 'proveedor',     N'SCD2: nombre del proveedor en esa versión.'),

/* ---- dim_producto ---- */
('dim_producto', NULL,               N'Productos integrados de dos fuentes: historial de las ventas (atributos SCD2) y catálogo oficial vigente (atributos SCD1). Grano: una versión de un producto.'),
('dim_producto', 'producto_key',     N'Clave sustituta de la versión (IDENTITY); -1 = producto desconocido.'),
('dim_producto', 'producto_id',      N'Número de artículo del Estado (item_no): clave de negocio.'),
('dim_producto', 'descripcion',      N'SCD2: descripción del producto.'),
('dim_producto', 'categoria_codigo', N'SCD2: código de categoría de la versión.'),
('dim_producto', 'categoria',        N'Nombre de la categoría (desde dim_categoria).'),
('dim_producto', 'familia',          N'Familia comercial de la categoría.'),
('dim_producto', 'proveedor_id',     N'SCD2: proveedor de la versión.'),
('dim_producto', 'proveedor',        N'Nombre vigente del proveedor.'),
('dim_producto', 'volumen_ml',       N'SCD2: contenido de la botella en mililitros.'),
('dim_producto', 'pack',             N'SCD2: botellas por caja.'),
('dim_producto', 'tamano_envase',    N'Banda de tamaño derivada de volumen_ml: Miniatura, Pequeño, Estándar (750 ml), Litro, Grande (1,75 L) o Extra grande.'),
('dim_producto', 'graduacion_proof', N'SCD1: graduación en proof según el catálogo (2 proof = 1 % de alcohol).'),
('dim_producto', 'edad_anios',       N'SCD1: años de añejamiento según el catálogo.'),
('dim_producto', 'upc',              N'SCD1: código de barras UPC.'),
('dim_producto', 'fecha_alta',       N'SCD1: fecha de alta en la lista de precios (list_on).'),
('dim_producto', 'precio_botella',   N'SCD1: precio por botella al minorista en el catálogo vigente (USD).'),
('dim_producto', 'costo_botella',    N'SCD1: costo por botella para el Estado en el catálogo vigente (USD).'),
('dim_producto', 'segmento_precio',  N'Segmento por precio equivalente a 750 ml: Económico (< 12), Estándar (< 25), Premium (< 45), Súper premium, o Sin precio de catálogo.'),
('dim_producto', 'en_catalogo',      N'1 = el artículo figura en el catálogo oficial vigente.'),

/* ---- dim_tienda ---- */
('dim_tienda', NULL,              N'Tiendas con licencia del condado de Johnson, integradas de las ventas (historial SCD2) y del registro de licencias (atributos SCD1). Grano: una versión de una tienda.'),
('dim_tienda', 'tienda_key',      N'Clave sustituta de la versión (IDENTITY); -1 = tienda desconocida.'),
('dim_tienda', 'tienda_id',       N'Número de tienda del Estado: clave de negocio.'),
('dim_tienda', 'nombre_tienda',   N'SCD2: nombre comercial en esa versión.'),
('dim_tienda', 'nombre_actual',   N'SCD1: nombre vigente, repetido en todas las versiones para agrupar.'),
('dim_tienda', 'cadena',          N'SCD1: cadena deducida del nombre (silver.ref_canal_tienda); INDEPENDIENTE si no coincide.'),
('dim_tienda', 'canal',           N'SCD1: canal de venta (Supermercado, Conveniencia y combustible, Licorería y tabaco, Farmacia, Hipermercado y club…).'),
('dim_tienda', 'direccion',       N'SCD2: dirección estandarizada.'),
('dim_tienda', 'ciudad',          N'SCD2: ciudad estandarizada.'),
('dim_tienda', 'codigo_postal',   N'SCD2: código postal.'),
('dim_tienda', 'estado_licencia', N'SCD1: Activa | Inactiva según el registro de licencias; Sin registro si no figura.'),
('dim_tienda', 'latitud',         N'SCD1: latitud del registro de licencias.'),
('dim_tienda', 'longitud',        N'SCD1: longitud del registro de licencias.'),
('dim_tienda', 'primera_compra',  N'Primer día con compras en el periodo cargado.'),
('dim_tienda', 'ultima_compra',   N'Último día con compras en el periodo cargado.'),

/* ---- Dimensiones de minería ---- */
('dim_modelo', NULL,              N'Modelos analíticos entrenados por los notebooks. Grano: un modelo.'),
('dim_modelo', 'modelo_key',      N'Clave sustituta (IDENTITY); -1 = modelo desconocido.'),
('dim_modelo', 'modelo_codigo',   N'Código único del modelo.'),
('dim_modelo', 'algoritmo',       N'Prophet | ARIMA (regresión armónica dinámica) | Ingenuo estacional | K-means | Árbol de decisión.'),
('dim_modelo', 'decision',        N'Decisión de la matriz que atiende (D1 … D4).'),
('dim_modelo', 'descripcion',     N'Descripción del modelo y de su uso.'),
('dim_modelo', 'parametros',      N'JSON con la configuración e hiperparámetros elegidos.'),
('dim_modelo', 'datos_entrada',   N'Vista de la capa Oro usada para entrenar.'),
('dim_modelo', 'entrenado_desde', N'Primera fecha de los datos de entrenamiento.'),
('dim_modelo', 'entrenado_hasta', N'Última fecha de los datos de entrenamiento.'),
('dim_modelo', 'es_elegido',      N'1 = modelo recomendado para la decisión.'),
('dim_modelo', 'entrenado_en',    N'Fecha y hora del entrenamiento.'),

('dim_serie', NULL,           N'Series temporales pronosticadas. Grano: una serie.'),
('dim_serie', 'serie_key',    N'Clave sustituta (IDENTITY); -1 = serie desconocida.'),
('dim_serie', 'serie_codigo', N'Código de la serie.'),
('dim_serie', 'descripcion',  N'Qué mide la serie.'),
('dim_serie', 'unidad',       N'Unidad de medida.'),
('dim_serie', 'granularidad', N'Periodicidad de la serie.'),
('dim_serie', 'vista_origen', N'Vista de la capa Oro de la que se lee la serie.'),

('dim_metrica', NULL,             N'Métricas de evaluación de modelos con su fórmula. Grano: una métrica.'),
('dim_metrica', 'metrica_key',    N'Clave sustituta (IDENTITY); -1 = métrica desconocida.'),
('dim_metrica', 'metrica_codigo', N'Código de la métrica (MAE, RMSE, MAPE, F1, SILUETA…).'),
('dim_metrica', 'nombre',         N'Nombre de la métrica en español.'),
('dim_metrica', 'formula',        N'Fórmula de cálculo.'),
('dim_metrica', 'mejor_si',       N'Sentido de mejora: menor | mayor | cero | 95 | n/a.'),

('dim_segmento', NULL,             N'Segmentos de tiendas producidos por k-means. Grano: un cluster de un modelo.'),
('dim_segmento', 'segmento_key',   N'Clave sustituta (IDENTITY); -1 = sin segmento.'),
('dim_segmento', 'modelo_codigo',  N'Modelo k-means que generó el segmento.'),
('dim_segmento', 'cluster_id',     N'Número de cluster devuelto por k-means.'),
('dim_segmento', 'segmento',       N'Nombre de negocio del segmento.'),
('dim_segmento', 'descripcion',    N'Perfil del segmento según su centroide.'),
('dim_segmento', 'nivel_servicio', N'Acción recomendada para la decisión D2.'),

('dim_nivel_riesgo', NULL,               N'Niveles de riesgo de caída de compras con su umbral y acción (decisión D4). Grano: un nivel.'),
('dim_nivel_riesgo', 'nivel_riesgo_key', N'Clave sustituta (IDENTITY); -1 = sin evaluación.'),
('dim_nivel_riesgo', 'nivel',            N'Bajo | Medio | Alto.'),
('dim_nivel_riesgo', 'prob_desde',       N'Probabilidad mínima del nivel.'),
('dim_nivel_riesgo', 'prob_hasta',       N'Probabilidad máxima del nivel.'),
('dim_nivel_riesgo', 'accion',           N'Acción comercial asociada.'),
('dim_nivel_riesgo', 'orden',            N'Orden de presentación.'),

/* ---- fact_ventas ---- */
('fact_ventas', NULL,             N'Hecho transaccional de ventas mayoristas de licor del Estado de Iowa a las tiendas del condado de Johnson. Grano: una línea de factura (un producto) de una tienda en un día.'),
('fact_ventas', 'venta_key',      N'Clave sustituta de la línea (IDENTITY).'),
('fact_ventas', 'linea_id',       N'Clave de negocio de la línea: invoice_id (formato antiguo) o factura-artículo-secuencia (formato nuevo).'),
('fact_ventas', 'numero_factura', N'Dimensión degenerada: número de factura.'),
('fact_ventas', 'fecha_key',      N'FK a gold.dim_fecha: día de la factura.'),
('fact_ventas', 'tienda_key',     N'FK a gold.dim_tienda: versión de la tienda vigente ese día.'),
('fact_ventas', 'producto_key',   N'FK a gold.dim_producto: versión del producto vigente ese día.'),
('fact_ventas', 'categoria_key',  N'FK a gold.dim_categoria.'),
('fact_ventas', 'proveedor_key',  N'FK a gold.dim_proveedor: versión del proveedor vigente ese día.'),
('fact_ventas', 'geografia_key',  N'FK a gold.dim_geografia: ubicación declarada en la línea.'),
('fact_ventas', 'botellas',       N'Botellas vendidas (negativo en devoluciones). Aditiva.'),
('fact_ventas', 'litros',         N'Litros = botellas × volumen_ml / 1000, recalculado (regla V-COR-04). Aditiva.'),
('fact_ventas', 'venta_usd',      N'Importe facturado por el almacén estatal a la tienda (USD). Aditiva.'),
('fact_ventas', 'costo_usd',      N'Costo del Estado = botellas × costo por botella; NULL antes de 2025-07-01 porque la fuente no lo publicaba.'),
('fact_ventas', 'margen_usd',     N'venta_usd − costo_usd; NULL cuando no hay costo.'),
('fact_ventas', 'es_devolucion',  N'1 = línea de devolución (factura RINV).'),

/* ---- fact_ventas_tienda_mes ---- */
('fact_ventas_tienda_mes', NULL,                  N'Snapshot periódico denso: una fila por tienda y mes desde su primer mes con compras hasta el último mes cargado, incluidos los meses sin compras. Base de la decisión D4.'),
('fact_ventas_tienda_mes', 'tienda_id',           N'Clave de negocio de la tienda (parte de la PK).'),
('fact_ventas_tienda_mes', 'mes_key',             N'FK a gold.dim_fecha: día 1 del mes (AAAAMM01).'),
('fact_ventas_tienda_mes', 'tienda_key',          N'FK a gold.dim_tienda: última versión iniciada antes del fin de mes.'),
('fact_ventas_tienda_mes', 'geografia_key',       N'FK a gold.dim_geografia: ubicación de la última línea hasta el fin de mes.'),
('fact_ventas_tienda_mes', 'pedidos',             N'Facturas distintas del mes, sin devoluciones.'),
('fact_ventas_tienda_mes', 'lineas',              N'Líneas de factura del mes (incluye devoluciones).'),
('fact_ventas_tienda_mes', 'botellas',            N'Botellas netas del mes.'),
('fact_ventas_tienda_mes', 'litros',              N'Litros netos del mes.'),
('fact_ventas_tienda_mes', 'venta_usd',           N'Importe neto del mes (USD).'),
('fact_ventas_tienda_mes', 'productos_distintos', N'Productos distintos comprados en el mes, sin devoluciones.'),
('fact_ventas_tienda_mes', 'dias_con_pedido',     N'Días del mes con al menos un pedido.'),
('fact_ventas_tienda_mes', 'es_activa',           N'1 = la tienda hizo al menos un pedido en el mes; 0 = mes sin compras.'),

/* ---- fact_poblacion_condado ---- */
('fact_poblacion_condado', NULL,             N'Estimaciones anuales de población por condado de Iowa (Censo de EE. UU., vintage 2025). Grano: condado-año (al 1 de julio).'),
('fact_poblacion_condado', 'fecha_key',      N'FK a gold.dim_fecha: 1 de julio del año estimado.'),
('fact_poblacion_condado', 'poblacion',      N'Población estimada al 1 de julio.'),
('fact_poblacion_condado', 'nacimientos',    N'Nacimientos del periodo anual de estimación.'),
('fact_poblacion_condado', 'defunciones',    N'Defunciones del periodo anual de estimación.'),
('fact_poblacion_condado', 'migracion_neta', N'Migración neta (interna e internacional) del periodo.'),

/* ---- Hechos de minería ---- */
('fact_pronostico', NULL,            N'Valores reales, ajustados y pronosticados por modelo y semana, con intervalo del 95 % (decisión D1). Grano: modelo-serie-semana.'),
('fact_pronostico', 'fecha_key',     N'FK a gold.dim_fecha: lunes de la semana.'),
('fact_pronostico', 'tramo',         N'ENTRENAMIENTO | PRUEBA | FUTURO.'),
('fact_pronostico', 'valor_real',    N'Litros reales de la semana; NULL en el tramo FUTURO.'),
('fact_pronostico', 'pronostico',    N'Valor ajustado (entrenamiento) o pronosticado (prueba y futuro).'),
('fact_pronostico', 'limite_inf_95', N'Límite inferior del intervalo de predicción del 95 %.'),
('fact_pronostico', 'limite_sup_95', N'Límite superior del intervalo de predicción del 95 %.'),

('fact_metrica_modelo', NULL,       N'Métricas de evaluación de cada modelo. Grano: modelo-métrica-conjunto-corte.'),
('fact_metrica_modelo', 'conjunto', N'Conjunto evaluado: PRUEBA, VALIDACION_CRUZADA, ENTRENAMIENTO, SELECCION_K…'),
('fact_metrica_modelo', 'corte',    N'Horizonte, valor de k evaluado o TOTAL.'),
('fact_metrica_modelo', 'valor',    N'Valor de la métrica.'),

('fact_segmento_tienda', NULL,                  N'Asignación de cada tienda a un segmento k-means en una fecha de corte, con las variables de comportamiento usadas (decisión D2). Grano: tienda-modelo-fecha de corte.'),
('fact_segmento_tienda', 'recencia_dias',       N'Días entre la última compra y la fecha de corte.'),
('fact_segmento_tienda', 'pedidos_12m',         N'Pedidos de los 12 meses previos al corte.'),
('fact_segmento_tienda', 'venta_12m_usd',       N'Importe de los 12 meses previos al corte (USD).'),
('fact_segmento_tienda', 'litros_12m',          N'Litros de los 12 meses previos al corte.'),
('fact_segmento_tienda', 'ticket_promedio_usd', N'venta_12m_usd / pedidos_12m.'),
('fact_segmento_tienda', 'precio_medio_litro',  N'venta_12m_usd / litros_12m: mezcla de precio de la tienda.'),
('fact_segmento_tienda', 'productos_distintos', N'Productos distintos comprados en los 12 meses previos.'),
('fact_segmento_tienda', 'variacion_anual_pct', N'Variación % del importe frente a los 12 meses anteriores.'),
('fact_segmento_tienda', 'distancia_centroide', N'Distancia euclidiana, en variables estandarizadas, al centroide de su segmento.'),

('fact_riesgo_tienda', NULL,              N'Probabilidad de caída de compras por tienda y mes de corte, estimada con un árbol de decisión (decisión D4). Grano: tienda-modelo-fecha de corte.'),
('fact_riesgo_tienda', 'fecha_corte_key', N'FK a gold.dim_fecha: último día del mes de corte M.'),
('fact_riesgo_tienda', 'conjunto',        N'ENTRENAMIENTO | PRUEBA | VIGENTE (meses cuyo trimestre siguiente aún no ocurrió).'),
('fact_riesgo_tienda', 'probabilidad',    N'Puntaje de riesgo (0 a 1) que asigna el árbol de decisión, entrenado con clases balanceadas, a que la venta de M+1..M+3 sea menor al 50 % de la del mismo trimestre del año anterior. Ordena las tiendas por riesgo; no es una probabilidad calibrada.'),
('fact_riesgo_tienda', 'prediccion',      N'1 = el árbol predice caída (puntaje ≥ umbral registrado en dim_modelo.parametros).'),
('fact_riesgo_tienda', 'real_observado',  N'Etiqueta real (1 = hubo caída); NULL si el trimestre siguiente aún no ocurrió.'),
('fact_riesgo_tienda', 'regla',           N'Camino del árbol (condiciones) que explica la predicción.');

/* Aplicar: una propiedad por tabla y por columna (alta o actualización). */
DECLARE @tabla SYSNAME, @columna SYSNAME, @texto NVARCHAR(1000), @existe BIT;
DECLARE c CURSOR LOCAL FAST_FORWARD FOR
    SELECT t.name, NULL, d.descripcion
    FROM @d d JOIN sys.tables t ON t.name = d.tabla AND t.schema_id = SCHEMA_ID(N'gold')
    WHERE d.columna IS NULL
    UNION ALL
    SELECT t.name, col.name, COALESCE(dp.descripcion, dc.descripcion)
    FROM sys.tables t
    JOIN sys.columns col ON col.object_id = t.object_id
    LEFT JOIN @d dp ON dp.tabla = t.name AND dp.columna = col.name
    LEFT JOIN @d dc ON dc.tabla = N'*' AND dc.columna = col.name
    WHERE t.schema_id = SCHEMA_ID(N'gold') AND COALESCE(dp.descripcion, dc.descripcion) IS NOT NULL;
OPEN c;
FETCH NEXT FROM c INTO @tabla, @columna, @texto;
WHILE @@FETCH_STATUS = 0
BEGIN
    SET @existe = CASE WHEN EXISTS (
        SELECT 1 FROM sys.extended_properties
        WHERE class = 1 AND name = N'MS_Description' AND major_id = OBJECT_ID(N'gold.' + QUOTENAME(@tabla))
          AND minor_id = ISNULL(COLUMNPROPERTY(OBJECT_ID(N'gold.' + QUOTENAME(@tabla)), @columna, 'ColumnId'), 0)) THEN 1 ELSE 0 END;
    IF @columna IS NULL AND @existe = 1
        EXEC sys.sp_updateextendedproperty @name = N'MS_Description', @value = @texto,
             @level0type = N'SCHEMA', @level0name = N'gold', @level1type = N'TABLE', @level1name = @tabla;
    ELSE IF @columna IS NULL
        EXEC sys.sp_addextendedproperty @name = N'MS_Description', @value = @texto,
             @level0type = N'SCHEMA', @level0name = N'gold', @level1type = N'TABLE', @level1name = @tabla;
    ELSE IF @existe = 1
        EXEC sys.sp_updateextendedproperty @name = N'MS_Description', @value = @texto,
             @level0type = N'SCHEMA', @level0name = N'gold', @level1type = N'TABLE', @level1name = @tabla,
             @level2type = N'COLUMN', @level2name = @columna;
    ELSE
        EXEC sys.sp_addextendedproperty @name = N'MS_Description', @value = @texto,
             @level0type = N'SCHEMA', @level0name = N'gold', @level1type = N'TABLE', @level1name = @tabla,
             @level2type = N'COLUMN', @level2name = @columna;
    FETCH NEXT FROM c INTO @tabla, @columna, @texto;
END;
CLOSE c; DEALLOCATE c;
GO

CREATE OR ALTER VIEW gold.vw_diccionario_datos
AS
SELECT t.name                                         AS tabla,
       CASE WHEN t.name LIKE N'dim[_]%' THEN N'Dimensión' ELSE N'Hecho' END AS tipo_tabla,
       CONVERT(NVARCHAR(1000), et.value)              AS descripcion_tabla,
       col.column_id                                  AS orden,
       col.name                                       AS columna,
       ty.name + CASE
           WHEN ty.name IN (N'varchar', N'char', N'varbinary') THEN N'(' + IIF(col.max_length = -1, N'MAX', CONVERT(NVARCHAR(5), col.max_length)) + N')'
           WHEN ty.name IN (N'nvarchar', N'nchar')             THEN N'(' + IIF(col.max_length = -1, N'MAX', CONVERT(NVARCHAR(5), col.max_length / 2)) + N')'
           WHEN ty.name IN (N'decimal', N'numeric')            THEN N'(' + CONVERT(NVARCHAR(3), col.precision) + N',' + CONVERT(NVARCHAR(3), col.scale) + N')'
           ELSE N'' END                               AS tipo_dato,
       IIF(col.is_nullable = 1, N'Sí', N'No')         AS admite_nulos,
       CONCAT(IIF(pk.column_id IS NOT NULL, N'PK', NULL),
              IIF(pk.column_id IS NOT NULL AND fk.referencia IS NOT NULL, N' · ', NULL),
              IIF(fk.referencia IS NOT NULL, N'FK → ' + fk.referencia, NULL),
              IIF(col.is_identity = 1, N' (IDENTITY)', NULL))  AS clave,
       CONVERT(NVARCHAR(1000), ec.value)              AS descripcion
FROM sys.tables t
JOIN sys.columns col ON col.object_id = t.object_id
JOIN sys.types ty    ON ty.user_type_id = col.user_type_id
LEFT JOIN sys.extended_properties et ON et.class = 1 AND et.major_id = t.object_id AND et.minor_id = 0 AND et.name = N'MS_Description'
LEFT JOIN sys.extended_properties ec ON ec.class = 1 AND ec.major_id = t.object_id AND ec.minor_id = col.column_id AND ec.name = N'MS_Description'
OUTER APPLY (SELECT TOP 1 ic.column_id
             FROM sys.indexes i JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
             WHERE i.object_id = t.object_id AND i.is_primary_key = 1 AND ic.column_id = col.column_id) pk
OUTER APPLY (SELECT TOP 1 OBJECT_SCHEMA_NAME(fkc.referenced_object_id) + N'.' + OBJECT_NAME(fkc.referenced_object_id) AS referencia
             FROM sys.foreign_key_columns fkc
             WHERE fkc.parent_object_id = t.object_id AND fkc.parent_column_id = col.column_id) fk
WHERE t.schema_id = SCHEMA_ID(N'gold');
GO

/* Control de completitud: ninguna tabla ni columna de Oro sin descripción. */
DECLARE @faltan NVARCHAR(MAX) = (
    SELECT STRING_AGG(CONVERT(NVARCHAR(MAX), tabla + N'.' + columna), N', ')
    FROM gold.vw_diccionario_datos WHERE descripcion IS NULL OR descripcion_tabla IS NULL);
IF @faltan IS NOT NULL
BEGIN
    DECLARE @msg NVARCHAR(2048) = LEFT(N'Diccionario incompleto, sin descripción: ' + @faltan, 2048);
    THROW 50040, @msg, 1;
END;
PRINT N'Diccionario de datos de Oro completo.';
GO

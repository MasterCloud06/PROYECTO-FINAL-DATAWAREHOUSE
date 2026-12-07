/* =====================================================================
   ÁMBAR · INF432 · 03_gold/03_miembros_y_semillas.sql
   1) Miembro desconocido (clave -1) en cada dimensión: toda fila de hecho
      sin correspondencia apunta a él en lugar de perderse o romper la FK.
      (dim_fecha recibe su -1 en gold.usp_generar_dim_fecha.)
   2) Dimensiones estáticas: series, métricas de evaluación y niveles de riesgo.
   Re-ejecutable.
   ===================================================================== */
USE DW_AMBAR;
GO

IF NOT EXISTS (SELECT 1 FROM gold.dim_condado WHERE condado_key = -1)
BEGIN
    SET IDENTITY_INSERT gold.dim_condado ON;
    INSERT INTO gold.dim_condado (condado_key, condado_fips, condado, estado, poblacion_ultima, anio_poblacion, lote_id)
    VALUES (-1, '00000', N'DESCONOCIDO', 'ND', NULL, NULL, 0);
    SET IDENTITY_INSERT gold.dim_condado OFF;
END;
IF NOT EXISTS (SELECT 1 FROM gold.dim_geografia WHERE geografia_key = -1)
BEGIN
    SET IDENTITY_INSERT gold.dim_geografia ON;
    INSERT INTO gold.dim_geografia (geografia_key, codigo_postal, ciudad, condado_fips, condado, estado, lote_id)
    VALUES (-1, '00000', N'DESCONOCIDA', '00000', N'DESCONOCIDO', 'ND', 0);
    SET IDENTITY_INSERT gold.dim_geografia OFF;
END;
IF NOT EXISTS (SELECT 1 FROM gold.dim_categoria WHERE categoria_key = -1)
BEGIN
    SET IDENTITY_INSERT gold.dim_categoria ON;
    INSERT INTO gold.dim_categoria (categoria_key, categoria_codigo, categoria, familia, lote_id)
    VALUES (-1, 'N/D', N'DESCONOCIDA', N'Desconocida', 0);
    SET IDENTITY_INSERT gold.dim_categoria OFF;
END;
IF NOT EXISTS (SELECT 1 FROM gold.dim_proveedor WHERE proveedor_key = -1)
BEGIN
    SET IDENTITY_INSERT gold.dim_proveedor ON;
    INSERT INTO gold.dim_proveedor (proveedor_key, proveedor_id, proveedor, valido_desde, valido_hasta, es_actual, version, lote_id)
    VALUES (-1, -1, N'DESCONOCIDO', '19000101', '99991231', 1, 1, 0);
    SET IDENTITY_INSERT gold.dim_proveedor OFF;
END;
IF NOT EXISTS (SELECT 1 FROM gold.dim_producto WHERE producto_key = -1)
BEGIN
    SET IDENTITY_INSERT gold.dim_producto ON;
    INSERT INTO gold.dim_producto (producto_key, producto_id, descripcion, categoria_codigo, categoria, familia, proveedor_id,
                                   proveedor, volumen_ml, pack, tamano_envase, graduacion_proof, edad_anios, upc, fecha_alta,
                                   precio_botella, costo_botella, segmento_precio, en_catalogo, valido_desde, valido_hasta,
                                   es_actual, version, lote_id)
    VALUES (-1, 'N/D', N'DESCONOCIDO', 'N/D', N'DESCONOCIDA', N'Desconocida', -1, N'DESCONOCIDO', 0, 0, N'Desconocido',
            NULL, NULL, NULL, NULL, NULL, NULL, N'Sin precio de catálogo', 0, '19000101', '99991231', 1, 1, 0);
    SET IDENTITY_INSERT gold.dim_producto OFF;
END;
IF NOT EXISTS (SELECT 1 FROM gold.dim_tienda WHERE tienda_key = -1)
BEGIN
    SET IDENTITY_INSERT gold.dim_tienda ON;
    INSERT INTO gold.dim_tienda (tienda_key, tienda_id, nombre_tienda, nombre_actual, cadena, canal, direccion, ciudad,
                                 codigo_postal, estado_licencia, latitud, longitud, primera_compra, ultima_compra,
                                 valido_desde, valido_hasta, es_actual, version, lote_id)
    VALUES (-1, -1, N'DESCONOCIDA', N'DESCONOCIDA', N'DESCONOCIDA', N'Otro', N'DESCONOCIDA', N'DESCONOCIDA', '00000',
            N'Sin registro', NULL, NULL, NULL, NULL, '19000101', '99991231', 1, 1, 0);
    SET IDENTITY_INSERT gold.dim_tienda OFF;
END;
IF NOT EXISTS (SELECT 1 FROM gold.dim_modelo WHERE modelo_key = -1)
BEGIN
    SET IDENTITY_INSERT gold.dim_modelo ON;
    INSERT INTO gold.dim_modelo (modelo_key, modelo_codigo, algoritmo, decision, descripcion, es_elegido)
    VALUES (-1, 'N/D', N'Desconocido', 'ND', N'Miembro desconocido', 0);
    SET IDENTITY_INSERT gold.dim_modelo OFF;
END;
IF NOT EXISTS (SELECT 1 FROM gold.dim_serie WHERE serie_key = -1)
BEGIN
    SET IDENTITY_INSERT gold.dim_serie ON;
    INSERT INTO gold.dim_serie (serie_key, serie_codigo, descripcion, unidad, granularidad, vista_origen)
    VALUES (-1, 'N/D', N'Serie desconocida', N'N/D', N'N/D', N'N/D');
    SET IDENTITY_INSERT gold.dim_serie OFF;
END;
IF NOT EXISTS (SELECT 1 FROM gold.dim_metrica WHERE metrica_key = -1)
BEGIN
    SET IDENTITY_INSERT gold.dim_metrica ON;
    INSERT INTO gold.dim_metrica (metrica_key, metrica_codigo, nombre, formula, mejor_si)
    VALUES (-1, 'N/D', N'Métrica desconocida', N'N/D', N'N/D');
    SET IDENTITY_INSERT gold.dim_metrica OFF;
END;
IF NOT EXISTS (SELECT 1 FROM gold.dim_segmento WHERE segmento_key = -1)
BEGIN
    SET IDENTITY_INSERT gold.dim_segmento ON;
    INSERT INTO gold.dim_segmento (segmento_key, modelo_codigo, cluster_id, segmento, descripcion, nivel_servicio)
    VALUES (-1, 'N/D', -1, N'Sin segmento', N'Tienda sin compras en los últimos 12 meses o sin segmentar', NULL);
    SET IDENTITY_INSERT gold.dim_segmento OFF;
END;
IF NOT EXISTS (SELECT 1 FROM gold.dim_nivel_riesgo WHERE nivel_riesgo_key = -1)
BEGIN
    SET IDENTITY_INSERT gold.dim_nivel_riesgo ON;
    INSERT INTO gold.dim_nivel_riesgo (nivel_riesgo_key, nivel, prob_desde, prob_hasta, accion, orden)
    VALUES (-1, N'N/D', 0, 0, N'Sin evaluación', 0);
    SET IDENTITY_INSERT gold.dim_nivel_riesgo OFF;
END;
GO

/* ---------------------- Dimensiones estáticas ---------------------- */
MERGE gold.dim_serie AS t
USING (VALUES
 ('LITROS_SEMANALES', N'Litros netos despachados por semana (lunes a domingo) a las tiendas con licencia del condado de Johnson, Iowa',
  N'litros', N'Semanal', N'gold.vw_serie_semanal_litros')
) AS s (serie_codigo, descripcion, unidad, granularidad, vista_origen)
ON t.serie_codigo = s.serie_codigo
WHEN MATCHED THEN UPDATE SET descripcion = s.descripcion, unidad = s.unidad, granularidad = s.granularidad, vista_origen = s.vista_origen
WHEN NOT MATCHED THEN INSERT (serie_codigo, descripcion, unidad, granularidad, vista_origen)
                      VALUES (s.serie_codigo, s.descripcion, s.unidad, s.granularidad, s.vista_origen);
GO

MERGE gold.dim_metrica AS t
USING (VALUES
 ('MAE',            N'Error absoluto medio',                 N'MAE = (1/n) Σ |yₜ − ŷₜ|',                                   N'menor'),
 ('RMSE',           N'Raíz del error cuadrático medio',      N'RMSE = √[(1/n) Σ (yₜ − ŷₜ)²]',                              N'menor'),
 ('MAPE',           N'Error porcentual absoluto medio',      N'MAPE = (100/n) Σ |yₜ − ŷₜ| / |yₜ|  (indefinido si yₜ = 0)',   N'menor'),
 ('WAPE',           N'Error porcentual absoluto ponderado',  N'WAPE = 100 · Σ |yₜ − ŷₜ| / Σ |yₜ|',                         N'menor'),
 ('SESGO_PCT',      N'Sesgo porcentual',                     N'Sesgo = 100 · Σ (ŷₜ − yₜ) / Σ yₜ',                          N'cero'),
 ('COBERTURA_95',   N'Cobertura del intervalo del 95 %',     N'% de semanas de prueba con yₜ dentro de [li, ls]',           N'95'),
 ('ACCURACY',       N'Exactitud',                            N'(VP + VN) / (VP + VN + FP + FN)',                            N'mayor'),
 ('PRECISION',      N'Precisión (clase positiva)',           N'VP / (VP + FP)',                                             N'mayor'),
 ('RECALL',         N'Sensibilidad (clase positiva)',        N'VP / (VP + FN)',                                             N'mayor'),
 ('F1',             N'Puntaje F1',                           N'2 · Precisión · Sensibilidad / (Precisión + Sensibilidad)', N'mayor'),
 ('ROC_AUC',        N'Área bajo la curva ROC',               N'P(probabilidad de un positivo > la de un negativo)',        N'mayor'),
 ('PR_AUC',         N'Área bajo la curva precisión-sensibilidad', N'Precisión media ponderada por la sensibilidad (average precision)', N'mayor'),
 ('TASA_POSITIVOS', N'Tasa de positivos observada',          N'positivos / total',                                         N'n/a'),
 ('SILUETA',        N'Coeficiente de silueta',               N's = (b − a) / max(a, b), promedio de todas las tiendas',    N'mayor'),
 ('DAVIES_BOULDIN', N'Índice de Davies-Bouldin',             N'(1/k) Σ máxⱼ (σᵢ + σⱼ) / d(cᵢ, cⱼ)',                        N'menor'),
 ('CALINSKI',       N'Índice de Calinski-Harabasz',          N'[tr(B)/(k−1)] / [tr(W)/(n−k)]',                             N'mayor'),
 ('INERCIA',        N'Inercia (suma de cuadrados intra-grupo)', N'Σ ‖xᵢ − c(xᵢ)‖²',                                        N'menor')
) AS s (metrica_codigo, nombre, formula, mejor_si)
ON t.metrica_codigo = s.metrica_codigo
WHEN MATCHED THEN UPDATE SET nombre = s.nombre, formula = s.formula, mejor_si = s.mejor_si
WHEN NOT MATCHED THEN INSERT (metrica_codigo, nombre, formula, mejor_si) VALUES (s.metrica_codigo, s.nombre, s.formula, s.mejor_si);
GO

MERGE gold.dim_nivel_riesgo AS t
USING (VALUES
 (N'Bajo',  0.0000, 0.3499, N'Seguimiento normal: frecuencia de visita y reposición habituales.', 1),
 (N'Medio', 0.3500, 0.6499, N'Llamada comercial en el mes y revisión del surtido y del crédito.', 2),
 (N'Alto',  0.6500, 1.0000, N'Visita prioritaria del ejecutivo de cuenta antes del próximo pedido.', 3)
) AS s (nivel, prob_desde, prob_hasta, accion, orden)
ON t.nivel = s.nivel
WHEN MATCHED THEN UPDATE SET prob_desde = s.prob_desde, prob_hasta = s.prob_hasta, accion = s.accion, orden = s.orden
WHEN NOT MATCHED THEN INSERT (nivel, prob_desde, prob_hasta, accion, orden) VALUES (s.nivel, s.prob_desde, s.prob_hasta, s.accion, s.orden);
GO
PRINT N'Miembros desconocidos y dimensiones estáticas listos.';
GO

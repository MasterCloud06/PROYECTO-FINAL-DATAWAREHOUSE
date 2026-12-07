/* =====================================================================
   ÁMBAR · INF432 · 03_gold/01_tablas_gold.sql
   Capa Oro: modelo dimensional en estrella.
     12 dimensiones: fecha (generada), tienda (SCD2), producto (SCD2),
        categoría, proveedor (SCD2), geografía, condado, modelo,
        segmento, nivel de riesgo, serie y métrica.
     7 hechos:
        fact_ventas              transaccional (grano: una línea de pedido)
        fact_ventas_tienda_mes   instantánea periódica (tienda × mes)
        fact_poblacion_condado   instantánea periódica (condado × año)
        fact_pronostico          resultados Prophet/ARIMA/referencia (modelo × serie × semana)
        fact_metrica_modelo      evaluación de modelos (modelo × métrica × conjunto × corte)
        fact_segmento_tienda     resultados k-means (tienda × corrida)
        fact_riesgo_tienda       resultados árbol de decisión (tienda × fecha de corte)
   Toda dimensión tiene miembro desconocido con clave -1.
   ===================================================================== */
USE DW_AMBAR;
GO

/* ============================ DIMENSIONES ============================ */

IF OBJECT_ID(N'gold.dim_fecha', N'U') IS NULL
CREATE TABLE gold.dim_fecha (
    fecha_key      INT           NOT NULL CONSTRAINT PK_dim_fecha PRIMARY KEY,   -- AAAAMMDD
    fecha          DATE          NOT NULL CONSTRAINT UQ_dim_fecha_fecha UNIQUE,
    anio           SMALLINT      NOT NULL,
    semestre       TINYINT       NOT NULL,
    trimestre      TINYINT       NOT NULL,
    mes            TINYINT       NOT NULL,
    nombre_mes     NVARCHAR(12)  NOT NULL,
    mes_abrev      NVARCHAR(3)   NOT NULL,
    anio_mes       CHAR(7)       NOT NULL,
    anio_trimestre CHAR(7)       NOT NULL,
    dia            TINYINT       NOT NULL,
    dia_semana     TINYINT       NOT NULL,   -- 1 = lunes ... 7 = domingo
    nombre_dia     NVARCHAR(12)  NOT NULL,
    es_fin_semana  BIT           NOT NULL,
    semana_iso     TINYINT       NOT NULL,
    anio_iso       SMALLINT      NOT NULL,
    inicio_semana  DATE          NOT NULL,   -- lunes de la semana: grano de la serie de pronóstico
    inicio_mes     DATE          NOT NULL,
    dia_del_anio   SMALLINT      NOT NULL,
    es_feriado     BIT           NOT NULL,
    nombre_feriado NVARCHAR(60)  NULL,
    es_dia_habil   BIT           NOT NULL    -- lunes a viernes y no feriado estatal (Iowa Code §1C.2)
);
GO

IF OBJECT_ID(N'gold.dim_condado', N'U') IS NULL
CREATE TABLE gold.dim_condado (
    condado_key     INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_dim_condado PRIMARY KEY,
    condado_fips    CHAR(5)       NOT NULL CONSTRAINT UQ_dim_condado_fips UNIQUE,  -- clave de negocio
    condado         NVARCHAR(60)  NOT NULL,
    estado          CHAR(2)       NOT NULL,
    poblacion_ultima INT          NULL,      -- SCD1: último año publicado por el Censo
    anio_poblacion  SMALLINT      NULL,
    lote_id         INT           NOT NULL,
    actualizado_en  DATETIME2(0)  NOT NULL CONSTRAINT DF_dim_condado_act DEFAULT SYSDATETIME()
);
GO

IF OBJECT_ID(N'gold.dim_geografia', N'U') IS NULL
CREATE TABLE gold.dim_geografia (
    geografia_key  INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_dim_geografia PRIMARY KEY,
    codigo_postal  CHAR(5)       NOT NULL,
    ciudad         NVARCHAR(100) NOT NULL,
    condado_fips   CHAR(5)       NOT NULL,
    condado        NVARCHAR(60)  NOT NULL,
    estado         CHAR(2)       NOT NULL,
    lote_id        INT           NOT NULL,
    actualizado_en DATETIME2(0)  NOT NULL CONSTRAINT DF_dim_geo_act DEFAULT SYSDATETIME(),
    CONSTRAINT UQ_dim_geografia UNIQUE (codigo_postal, ciudad, condado_fips)     -- clave de negocio
);
GO

IF OBJECT_ID(N'gold.dim_categoria', N'U') IS NULL
CREATE TABLE gold.dim_categoria (
    categoria_key    INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_dim_categoria PRIMARY KEY,
    categoria_codigo VARCHAR(10)   NOT NULL CONSTRAINT UQ_dim_categoria UNIQUE,   -- clave de negocio
    categoria        NVARCHAR(100) NOT NULL,   -- SCD1: último nombre estandarizado
    familia          NVARCHAR(40)  NOT NULL,
    lote_id          INT           NOT NULL,
    actualizado_en   DATETIME2(0)  NOT NULL CONSTRAINT DF_dim_cat_act DEFAULT SYSDATETIME()
);
GO

IF OBJECT_ID(N'gold.dim_proveedor', N'U') IS NULL
CREATE TABLE gold.dim_proveedor (
    proveedor_key  INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_dim_proveedor PRIMARY KEY,
    proveedor_id   INT           NOT NULL,     -- clave de negocio (vendor_number)
    proveedor      NVARCHAR(200) NOT NULL,     -- SCD2
    valido_desde   DATE          NOT NULL,
    valido_hasta   DATE          NOT NULL,     -- 9999-12-31 en la versión vigente
    es_actual      BIT           NOT NULL,
    version        SMALLINT      NOT NULL,
    lote_id        INT           NOT NULL,
    CONSTRAINT UQ_dim_proveedor_version UNIQUE (proveedor_id, valido_desde)
);
GO

IF OBJECT_ID(N'gold.dim_producto', N'U') IS NULL
CREATE TABLE gold.dim_producto (
    producto_key      INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_dim_producto PRIMARY KEY,
    producto_id       VARCHAR(20)   NOT NULL,    -- clave de negocio (item_no)
    -- atributos SCD2 (se versionan)
    descripcion       NVARCHAR(300) NOT NULL,
    categoria_codigo  VARCHAR(10)   NOT NULL,
    categoria         NVARCHAR(100) NOT NULL,
    familia           NVARCHAR(40)  NOT NULL,
    proveedor_id      INT           NOT NULL,
    proveedor         NVARCHAR(200) NOT NULL,
    volumen_ml        INT           NOT NULL,
    pack              SMALLINT      NOT NULL,
    -- atributos derivados y SCD1 (se sobrescriben)
    tamano_envase     NVARCHAR(30)  NOT NULL,
    graduacion_proof  DECIMAL(5,1)  NULL,
    edad_anios        SMALLINT      NULL,
    upc               VARCHAR(20)   NULL,
    fecha_alta        DATE          NULL,        -- list_on del catálogo
    precio_botella    DECIMAL(10,2) NULL,        -- vigente en el catálogo
    costo_botella     DECIMAL(10,2) NULL,
    segmento_precio   NVARCHAR(30)  NOT NULL,
    en_catalogo       BIT           NOT NULL,    -- aparece en el catálogo oficial vigente
    -- control SCD2
    valido_desde      DATE          NOT NULL,
    valido_hasta      DATE          NOT NULL,
    es_actual         BIT           NOT NULL,
    version           SMALLINT      NOT NULL,
    lote_id           INT           NOT NULL,
    CONSTRAINT UQ_dim_producto_version UNIQUE (producto_id, valido_desde)
);
GO

IF OBJECT_ID(N'gold.dim_tienda', N'U') IS NULL
CREATE TABLE gold.dim_tienda (
    tienda_key        INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_dim_tienda PRIMARY KEY,
    tienda_id         INT           NOT NULL,    -- clave de negocio (número de licencia/tienda)
    -- atributos SCD2
    nombre_tienda     NVARCHAR(200) NOT NULL,
    nombre_actual     NVARCHAR(200) NOT NULL,    -- SCD1: nombre vigente, igual en todas las versiones
    cadena            NVARCHAR(60)  NOT NULL,
    canal             NVARCHAR(40)  NOT NULL,
    direccion         NVARCHAR(200) NOT NULL,
    ciudad            NVARCHAR(100) NOT NULL,
    codigo_postal     CHAR(5)       NOT NULL,
    -- atributos SCD1
    estado_licencia   NVARCHAR(15)  NOT NULL,    -- Activa | Inactiva | Sin registro
    latitud           DECIMAL(9,6)  NULL,
    longitud          DECIMAL(9,6)  NULL,
    primera_compra    DATE          NULL,
    ultima_compra     DATE          NULL,
    -- control SCD2
    valido_desde      DATE          NOT NULL,
    valido_hasta      DATE          NOT NULL,
    es_actual         BIT           NOT NULL,
    version           SMALLINT      NOT NULL,
    lote_id           INT           NOT NULL,
    CONSTRAINT UQ_dim_tienda_version UNIQUE (tienda_id, valido_desde)
);
GO

/* ---- Dimensiones de los resultados de minería ---- */
IF OBJECT_ID(N'gold.dim_modelo', N'U') IS NULL
CREATE TABLE gold.dim_modelo (
    modelo_key       INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_dim_modelo PRIMARY KEY,
    modelo_codigo    VARCHAR(40)    NOT NULL CONSTRAINT UQ_dim_modelo UNIQUE,  -- p. ej. PROPHET_SEMANAL_V1
    algoritmo        NVARCHAR(40)   NOT NULL,   -- Prophet | ARIMA | Ingenuo estacional | K-means | Árbol de decisión
    decision         CHAR(2)        NOT NULL,   -- D1..D4 de la matriz de decisiones
    descripcion      NVARCHAR(300)  NULL,
    parametros       NVARCHAR(2000) NULL,       -- JSON con hiperparámetros elegidos
    datos_entrada    NVARCHAR(200)  NULL,       -- vista de la capa Oro usada
    entrenado_desde  DATE           NULL,
    entrenado_hasta  DATE           NULL,
    es_elegido       BIT            NOT NULL CONSTRAINT DF_dim_modelo_eleg DEFAULT 0,
    entrenado_en     DATETIME2(0)   NOT NULL CONSTRAINT DF_dim_modelo_ent DEFAULT SYSDATETIME()
);
GO

IF OBJECT_ID(N'gold.dim_serie', N'U') IS NULL
CREATE TABLE gold.dim_serie (
    serie_key     INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_dim_serie PRIMARY KEY,
    serie_codigo  VARCHAR(40)    NOT NULL CONSTRAINT UQ_dim_serie UNIQUE,
    descripcion   NVARCHAR(200)  NOT NULL,
    unidad        NVARCHAR(20)   NOT NULL,
    granularidad  NVARCHAR(20)   NOT NULL,
    vista_origen  NVARCHAR(128)  NOT NULL
);
GO

IF OBJECT_ID(N'gold.dim_metrica', N'U') IS NULL
CREATE TABLE gold.dim_metrica (
    metrica_key    INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_dim_metrica PRIMARY KEY,
    metrica_codigo VARCHAR(20)    NOT NULL CONSTRAINT UQ_dim_metrica UNIQUE,
    nombre         NVARCHAR(80)   NOT NULL,
    formula        NVARCHAR(300)  NOT NULL,
    mejor_si       NVARCHAR(10)   NOT NULL     -- menor | mayor
);
GO

IF OBJECT_ID(N'gold.dim_segmento', N'U') IS NULL
CREATE TABLE gold.dim_segmento (
    segmento_key        INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_dim_segmento PRIMARY KEY,
    modelo_codigo       VARCHAR(40)    NOT NULL,
    cluster_id          SMALLINT       NOT NULL,
    segmento            NVARCHAR(60)   NOT NULL,
    descripcion         NVARCHAR(400)  NULL,
    nivel_servicio      NVARCHAR(200)  NULL,    -- acción recomendada para la decisión D2
    CONSTRAINT UQ_dim_segmento UNIQUE (modelo_codigo, cluster_id)
);
GO

IF OBJECT_ID(N'gold.dim_nivel_riesgo', N'U') IS NULL
CREATE TABLE gold.dim_nivel_riesgo (
    nivel_riesgo_key  INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_dim_nivel_riesgo PRIMARY KEY,
    nivel             NVARCHAR(10)   NOT NULL CONSTRAINT UQ_dim_nivel_riesgo UNIQUE,
    prob_desde        DECIMAL(5,4)   NOT NULL,
    prob_hasta        DECIMAL(5,4)   NOT NULL,
    accion            NVARCHAR(300)  NOT NULL,
    orden             TINYINT        NOT NULL
);
GO

/* =============================== HECHOS =============================== */

/* Grano: una fila por línea de pedido (un producto pedido por una tienda en una factura y fecha). */
IF OBJECT_ID(N'gold.fact_ventas', N'U') IS NULL
CREATE TABLE gold.fact_ventas (
    venta_key       BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_fact_ventas PRIMARY KEY NONCLUSTERED,
    linea_id        VARCHAR(40)   NOT NULL,     -- clave de negocio de la línea (ver Plata)
    numero_factura  VARCHAR(30)   NOT NULL,     -- dimensión degenerada
    fecha_key       INT           NOT NULL CONSTRAINT FK_fv_fecha     REFERENCES gold.dim_fecha(fecha_key),
    tienda_key      INT           NOT NULL CONSTRAINT FK_fv_tienda    REFERENCES gold.dim_tienda(tienda_key),
    producto_key    INT           NOT NULL CONSTRAINT FK_fv_producto  REFERENCES gold.dim_producto(producto_key),
    categoria_key   INT           NOT NULL CONSTRAINT FK_fv_categoria REFERENCES gold.dim_categoria(categoria_key),
    proveedor_key   INT           NOT NULL CONSTRAINT FK_fv_proveedor REFERENCES gold.dim_proveedor(proveedor_key),
    geografia_key   INT           NOT NULL CONSTRAINT FK_fv_geografia REFERENCES gold.dim_geografia(geografia_key),
    botellas        INT           NOT NULL,
    litros          DECIMAL(12,3) NOT NULL,
    venta_usd       DECIMAL(12,2) NOT NULL,
    costo_usd       DECIMAL(12,2) NULL,          -- solo existe desde 2025-07-01 en la fuente
    margen_usd      DECIMAL(12,2) NULL,
    es_devolucion   BIT           NOT NULL,
    lote_id         INT           NOT NULL,
    CONSTRAINT UQ_fact_ventas_linea UNIQUE (linea_id)
);
GO
/* Diseño físico: almacenamiento en columnas para consultas analíticas sobre ~700 mil líneas. */
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'CCI_fact_ventas' AND object_id = OBJECT_ID(N'gold.fact_ventas'))
    CREATE CLUSTERED COLUMNSTORE INDEX CCI_fact_ventas ON gold.fact_ventas;
GO

/* Grano: una fila por tienda y mes calendario, desde su primer mes con compras hasta el último mes cargado
   (incluye meses sin compras con medidas en cero: permite medir inactividad). */
IF OBJECT_ID(N'gold.fact_ventas_tienda_mes', N'U') IS NULL
CREATE TABLE gold.fact_ventas_tienda_mes (
    tienda_id        INT           NOT NULL,
    mes_key          INT           NOT NULL CONSTRAINT FK_fvtm_fecha  REFERENCES gold.dim_fecha(fecha_key), -- día 1 del mes
    tienda_key       INT           NOT NULL CONSTRAINT FK_fvtm_tienda REFERENCES gold.dim_tienda(tienda_key),
    geografia_key    INT           NOT NULL CONSTRAINT FK_fvtm_geo    REFERENCES gold.dim_geografia(geografia_key),
    pedidos          INT           NOT NULL,
    lineas           INT           NOT NULL,
    botellas         INT           NOT NULL,
    litros           DECIMAL(14,3) NOT NULL,
    venta_usd        DECIMAL(14,2) NOT NULL,
    productos_distintos INT        NOT NULL,
    dias_con_pedido  TINYINT       NOT NULL,
    es_activa        BIT           NOT NULL,
    lote_id          INT           NOT NULL,
    CONSTRAINT PK_fact_ventas_tienda_mes PRIMARY KEY (tienda_id, mes_key)
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_fvtm_mes' AND object_id = OBJECT_ID(N'gold.fact_ventas_tienda_mes'))
    CREATE INDEX IX_fvtm_mes ON gold.fact_ventas_tienda_mes (mes_key) INCLUDE (tienda_key, venta_usd, litros, es_activa);
GO

/* Grano: una fila por condado de Iowa y año de estimación del Censo (al 1 de julio). */
IF OBJECT_ID(N'gold.fact_poblacion_condado', N'U') IS NULL
CREATE TABLE gold.fact_poblacion_condado (
    condado_key  INT     NOT NULL CONSTRAINT FK_fpc_condado REFERENCES gold.dim_condado(condado_key),
    fecha_key    INT     NOT NULL CONSTRAINT FK_fpc_fecha   REFERENCES gold.dim_fecha(fecha_key),
    poblacion    INT     NOT NULL,
    nacimientos  INT     NULL,
    defunciones  INT     NULL,
    migracion_neta INT   NULL,
    lote_id      INT     NOT NULL,
    CONSTRAINT PK_fact_poblacion_condado PRIMARY KEY (condado_key, fecha_key)
);
GO

/* Grano: una fila por modelo, serie y semana (ajuste, prueba o pronóstico futuro). */
IF OBJECT_ID(N'gold.fact_pronostico', N'U') IS NULL
CREATE TABLE gold.fact_pronostico (
    modelo_key     INT           NOT NULL CONSTRAINT FK_fp_modelo REFERENCES gold.dim_modelo(modelo_key),
    serie_key      INT           NOT NULL CONSTRAINT FK_fp_serie  REFERENCES gold.dim_serie(serie_key),
    fecha_key      INT           NOT NULL CONSTRAINT FK_fp_fecha  REFERENCES gold.dim_fecha(fecha_key), -- lunes de la semana
    tramo          VARCHAR(13)   NOT NULL,     -- ENTRENAMIENTO | PRUEBA | FUTURO
    valor_real     DECIMAL(14,3) NULL,
    pronostico     DECIMAL(14,3) NOT NULL,
    limite_inf_95  DECIMAL(14,3) NULL,
    limite_sup_95  DECIMAL(14,3) NULL,
    registrado_en  DATETIME2(0)  NOT NULL CONSTRAINT DF_fp_reg DEFAULT SYSDATETIME(),
    CONSTRAINT PK_fact_pronostico PRIMARY KEY (modelo_key, serie_key, fecha_key),
    CONSTRAINT CK_fp_tramo CHECK (tramo IN ('ENTRENAMIENTO','PRUEBA','FUTURO'))
);
GO

/* Grano: una fila por modelo, métrica, conjunto de evaluación y corte/horizonte. */
IF OBJECT_ID(N'gold.fact_metrica_modelo', N'U') IS NULL
CREATE TABLE gold.fact_metrica_modelo (
    modelo_key   INT            NOT NULL CONSTRAINT FK_fmm_modelo  REFERENCES gold.dim_modelo(modelo_key),
    metrica_key  INT            NOT NULL CONSTRAINT FK_fmm_metrica REFERENCES gold.dim_metrica(metrica_key),
    conjunto     VARCHAR(30)    NOT NULL,     -- PRUEBA | VALIDACION_CRUZADA | ENTRENAMIENTO | SELECCION_K ...
    corte        VARCHAR(30)    NOT NULL,     -- horizonte, k evaluado o 'TOTAL'
    valor        DECIMAL(18,6)  NOT NULL,
    registrado_en DATETIME2(0)  NOT NULL CONSTRAINT DF_fmm_reg DEFAULT SYSDATETIME(),
    CONSTRAINT PK_fact_metrica_modelo PRIMARY KEY (modelo_key, metrica_key, conjunto, corte)
);
GO

/* Grano: una fila por tienda y corrida de segmentación (fecha de corte de las variables). */
IF OBJECT_ID(N'gold.fact_segmento_tienda', N'U') IS NULL
CREATE TABLE gold.fact_segmento_tienda (
    tienda_key        INT           NOT NULL CONSTRAINT FK_fst_tienda   REFERENCES gold.dim_tienda(tienda_key),
    segmento_key      INT           NOT NULL CONSTRAINT FK_fst_segmento REFERENCES gold.dim_segmento(segmento_key),
    modelo_key        INT           NOT NULL CONSTRAINT FK_fst_modelo   REFERENCES gold.dim_modelo(modelo_key),
    fecha_corte_key   INT           NOT NULL CONSTRAINT FK_fst_fecha    REFERENCES gold.dim_fecha(fecha_key),
    recencia_dias     INT           NOT NULL,
    pedidos_12m       INT           NOT NULL,
    venta_12m_usd     DECIMAL(14,2) NOT NULL,
    litros_12m        DECIMAL(14,3) NOT NULL,
    ticket_promedio_usd DECIMAL(12,2) NOT NULL,
    precio_medio_litro DECIMAL(10,2) NOT NULL,
    productos_distintos INT         NOT NULL,
    variacion_anual_pct DECIMAL(9,2) NULL,
    distancia_centroide DECIMAL(12,6) NOT NULL,
    registrado_en     DATETIME2(0)  NOT NULL CONSTRAINT DF_fst_reg DEFAULT SYSDATETIME(),
    CONSTRAINT PK_fact_segmento_tienda PRIMARY KEY (tienda_key, modelo_key, fecha_corte_key)
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_fst_segmento' AND object_id = OBJECT_ID(N'gold.fact_segmento_tienda'))
    CREATE INDEX IX_fst_segmento ON gold.fact_segmento_tienda (segmento_key);
GO

/* Grano: una fila por tienda y fecha de corte en que se calcula el riesgo de caída del trimestre siguiente. */
IF OBJECT_ID(N'gold.fact_riesgo_tienda', N'U') IS NULL
CREATE TABLE gold.fact_riesgo_tienda (
    tienda_key        INT           NOT NULL CONSTRAINT FK_frt_tienda REFERENCES gold.dim_tienda(tienda_key),
    modelo_key        INT           NOT NULL CONSTRAINT FK_frt_modelo REFERENCES gold.dim_modelo(modelo_key),
    fecha_corte_key   INT           NOT NULL CONSTRAINT FK_frt_fecha  REFERENCES gold.dim_fecha(fecha_key),
    nivel_riesgo_key  INT           NOT NULL CONSTRAINT FK_frt_nivel  REFERENCES gold.dim_nivel_riesgo(nivel_riesgo_key),
    conjunto          VARCHAR(13)   NOT NULL,   -- ENTRENAMIENTO | PRUEBA | VIGENTE
    probabilidad      DECIMAL(6,4)  NOT NULL,
    prediccion        BIT           NOT NULL,
    real_observado    BIT           NULL,       -- NULL cuando el trimestre siguiente aún no ocurrió
    regla             NVARCHAR(600) NULL,       -- camino del árbol que explica la predicción
    registrado_en     DATETIME2(0)  NOT NULL CONSTRAINT DF_frt_reg DEFAULT SYSDATETIME(),
    CONSTRAINT PK_fact_riesgo_tienda PRIMARY KEY (tienda_key, modelo_key, fecha_corte_key)
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_frt_nivel' AND object_id = OBJECT_ID(N'gold.fact_riesgo_tienda'))
    CREATE INDEX IX_frt_nivel ON gold.fact_riesgo_tienda (nivel_riesgo_key, conjunto);
GO
PRINT N'Tablas de Oro listas.';
GO

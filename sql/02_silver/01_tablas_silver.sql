/* =====================================================================
   ÁMBAR · INF432 · 02_silver/01_tablas_silver.sql
   Capa Plata: una tabla limpia, tipada y estandarizada por entidad de
   negocio, más tres tablas de referencia mantenidas por el equipo
   (equivalencias de texto, canal de venta y familia de categoría).
   Las tablas de datos se recargan completas en cada lote con
   silver.usp_cargar_plata; las de referencia, con 02_reglas_y_referencias.sql.
   ===================================================================== */
USE DW_AMBAR;
GO

/* Grano: una línea de pedido válida y única (sin duplicados exactos). */
IF OBJECT_ID(N'silver.ventas', N'U') IS NULL
CREATE TABLE silver.ventas (
    linea_id          VARCHAR(40)   NOT NULL CONSTRAINT PK_silver_ventas PRIMARY KEY,
    numero_factura    VARCHAR(20)   NOT NULL,
    formato_factura   CHAR(1)       NOT NULL CONSTRAINT CK_sv_formato CHECK (formato_factura IN ('A','N')),
                                    -- A: hasta 2025-08 (11 dígitos = factura + línea) | N: desde 2025-09 (solo factura)
    es_devolucion     BIT           NOT NULL,
    fecha             DATE          NOT NULL,
    tienda_id         INT           NOT NULL,
    nombre_tienda     NVARCHAR(200) NOT NULL,
    direccion         NVARCHAR(200) NULL,
    ciudad            NVARCHAR(100) NULL,
    codigo_postal     CHAR(5)       NULL,
    condado_fips      CHAR(5)       NULL,
    condado           NVARCHAR(60)  NULL,
    categoria_codigo  VARCHAR(10)   NOT NULL,
    categoria         NVARCHAR(100) NOT NULL,
    proveedor_id      INT           NULL,
    proveedor         NVARCHAR(200) NULL,
    producto_id       VARCHAR(20)   NOT NULL,
    descripcion       NVARCHAR(300) NOT NULL,
    pack              SMALLINT      NOT NULL,
    volumen_ml        INT           NOT NULL,
    costo_botella     DECIMAL(10,2) NULL,      -- la fuente lo publica solo desde 2025-07-01
    precio_botella    DECIMAL(10,2) NULL,
    botellas          INT           NOT NULL,  -- negativo en devoluciones
    venta_usd         DECIMAL(12,2) NOT NULL,  -- importe facturado por el almacén estatal (cifra oficial)
    litros            DECIMAL(12,3) NOT NULL,  -- recalculado: botellas × volumen_ml / 1000 (V-COR-04)
    litros_fuente     DECIMAL(12,3) NULL,      -- valor publicado, para trazabilidad
    bronze_id         BIGINT        NOT NULL,
    archivo_id        INT           NOT NULL,
    lote_id           INT           NOT NULL
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_sv_producto_fecha' AND object_id = OBJECT_ID(N'silver.ventas'))
    CREATE INDEX IX_sv_producto_fecha ON silver.ventas (producto_id, fecha)
        INCLUDE (descripcion, categoria_codigo, categoria, proveedor_id, proveedor, volumen_ml, pack);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_sv_tienda_fecha' AND object_id = OBJECT_ID(N'silver.ventas'))
    CREATE INDEX IX_sv_tienda_fecha ON silver.ventas (tienda_id, fecha)
        INCLUDE (nombre_tienda, direccion, ciudad, codigo_postal, condado_fips);
GO

/* Grano: un producto del catálogo oficial vigente (una fila por item_no). */
IF OBJECT_ID(N'silver.productos', N'U') IS NULL
CREATE TABLE silver.productos (
    producto_id       VARCHAR(20)   NOT NULL CONSTRAINT PK_silver_productos PRIMARY KEY,
    descripcion       NVARCHAR(300) NOT NULL,
    categoria         NVARCHAR(100) NULL,
    proveedor_id      INT           NULL,
    proveedor         NVARCHAR(200) NULL,
    volumen_ml        INT           NULL,
    pack              SMALLINT      NULL,
    inner_pack        SMALLINT      NULL,
    edad_anios        SMALLINT      NULL,
    graduacion_proof  DECIMAL(5,1)  NULL,
    fecha_alta        DATE          NULL,
    upc               VARCHAR(20)   NULL,
    scc               VARCHAR(20)   NULL,
    costo_botella     DECIMAL(10,2) NULL,
    costo_caja        DECIMAL(10,2) NULL,
    precio_botella    DECIMAL(10,2) NULL,
    fecha_reporte     DATE          NULL,
    bronze_id         BIGINT        NOT NULL,
    archivo_id        INT           NOT NULL,
    lote_id           INT           NOT NULL
);
GO

/* Grano: una tienda del registro oficial de licencias (todo Iowa). */
IF OBJECT_ID(N'silver.tiendas', N'U') IS NULL
CREATE TABLE silver.tiendas (
    tienda_id         INT           NOT NULL CONSTRAINT PK_silver_tiendas PRIMARY KEY,
    tienda_codigo_fuente VARCHAR(10) NOT NULL,  -- tal como viene (con ceros a la izquierda)
    nombre_tienda     NVARCHAR(200) NOT NULL,
    estado_licencia   CHAR(1)       NULL,       -- A = activa | I = inactiva
    direccion         NVARCHAR(200) NULL,
    ciudad            NVARCHAR(100) NULL,
    estado_us         CHAR(2)       NULL,
    codigo_postal     CHAR(5)       NULL,
    latitud           DECIMAL(9,6)  NULL,
    longitud          DECIMAL(9,6)  NULL,
    fecha_reporte     DATE          NULL,
    bronze_id         BIGINT        NOT NULL,
    archivo_id        INT           NOT NULL,
    lote_id           INT           NOT NULL
);
GO

/* Grano: un condado de Iowa y un año de estimación del Censo (al 1 de julio). */
IF OBJECT_ID(N'silver.poblacion_condado', N'U') IS NULL
CREATE TABLE silver.poblacion_condado (
    condado_fips      CHAR(5)       NOT NULL,
    anio              SMALLINT      NOT NULL,
    estado_fips       CHAR(2)       NOT NULL,
    condado           NVARCHAR(60)  NOT NULL,
    estado            NVARCHAR(60)  NOT NULL,
    poblacion         INT           NOT NULL,
    cambio_poblacion  INT           NULL,
    nacimientos       INT           NULL,
    defunciones       INT           NULL,
    migracion_neta    INT           NULL,
    bronze_id         BIGINT        NOT NULL,
    archivo_id        INT           NOT NULL,
    lote_id           INT           NOT NULL,
    CONSTRAINT PK_silver_poblacion PRIMARY KEY (condado_fips, anio)
);
GO

/* ------------------------- Tablas de referencia ------------------------- */
IF OBJECT_ID(N'silver.ref_equivalencia', N'U') IS NULL
CREATE TABLE silver.ref_equivalencia (
    dominio         VARCHAR(20)   NOT NULL,    -- CIUDAD | DIRECCION
    valor_origen    NVARCHAR(200) NOT NULL,    -- ya estandarizado (MAYÚSCULAS, espacios simples)
    valor_estandar  NVARCHAR(200) NOT NULL,
    justificacion   NVARCHAR(300) NOT NULL,
    CONSTRAINT PK_ref_equivalencia PRIMARY KEY (dominio, valor_origen)
);
GO

/* Canal y cadena de la tienda, deducidos del nombre comercial (primer patrón por prioridad). */
IF OBJECT_ID(N'silver.ref_canal_tienda', N'U') IS NULL
CREATE TABLE silver.ref_canal_tienda (
    patron     NVARCHAR(60)  NOT NULL CONSTRAINT PK_ref_canal_tienda PRIMARY KEY,   -- patrón LIKE
    prioridad  SMALLINT      NOT NULL,
    cadena     NVARCHAR(60)  NOT NULL,
    canal      NVARCHAR(40)  NOT NULL
);
GO

/* Familia comercial de cada categoría del Estado (primer patrón por prioridad). */
IF OBJECT_ID(N'silver.ref_familia_categoria', N'U') IS NULL
CREATE TABLE silver.ref_familia_categoria (
    patron     NVARCHAR(60)  NOT NULL CONSTRAINT PK_ref_familia_categoria PRIMARY KEY,
    prioridad  SMALLINT      NOT NULL,
    familia    NVARCHAR(40)  NOT NULL
);
GO
PRINT N'Tablas de Plata listas.';
GO

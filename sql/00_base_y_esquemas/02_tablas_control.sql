/* =====================================================================
   ÁMBAR · INF432 · 02_tablas_control.sql
   Tablas del esquema control: parámetros, lotes, archivos fuente,
   pasos ejecutados, cifras de control, reglas de calidad, rechazos,
   bitácora de transformaciones y errores.
   Re-ejecutable: solo crea lo que falta (no borra el historial).
   ===================================================================== */
USE DW_AMBAR;
GO

IF OBJECT_ID(N'control.parametro', N'U') IS NULL
CREATE TABLE control.parametro (
    nombre      VARCHAR(50)    NOT NULL CONSTRAINT PK_parametro PRIMARY KEY,
    valor       NVARCHAR(400)  NOT NULL,
    descripcion NVARCHAR(400)  NULL,
    actualizado DATETIME2(0)   NOT NULL CONSTRAINT DF_parametro_act DEFAULT SYSDATETIME()
);
GO

IF OBJECT_ID(N'control.lote_carga', N'U') IS NULL
CREATE TABLE control.lote_carga (
    lote_id  INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_lote_carga PRIMARY KEY,
    tipo     VARCHAR(20)    NOT NULL,   -- COMPLETA | BRONCE | PLATA | ORO | MINERIA
    estado   VARCHAR(12)    NOT NULL CONSTRAINT DF_lote_estado DEFAULT 'EN_CURSO',
    inicio   DATETIME2(3)   NOT NULL CONSTRAINT DF_lote_inicio DEFAULT SYSDATETIME(),
    fin      DATETIME2(3)   NULL,
    usuario  NVARCHAR(128)  NOT NULL CONSTRAINT DF_lote_usuario DEFAULT ORIGINAL_LOGIN(),
    equipo   NVARCHAR(128)  NOT NULL CONSTRAINT DF_lote_equipo DEFAULT HOST_NAME(),
    mensaje  NVARCHAR(4000) NULL,
    CONSTRAINT CK_lote_estado CHECK (estado IN ('EN_CURSO','EXITOSO','FALLIDO'))
);
GO

/* Inventario de archivos que la capa Bronce debe leer. Las filas esperadas
   y el SHA-256 provienen de data/raw/manifiesto_fuentes.csv (cifra FUENTE->BRONCE). */
IF OBJECT_ID(N'control.archivo_fuente', N'U') IS NULL
CREATE TABLE control.archivo_fuente (
    archivo_id     INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_archivo_fuente PRIMARY KEY,
    fuente         VARCHAR(30)    NOT NULL,   -- VENTAS | PRODUCTOS | TIENDAS | CENSO
    ruta_relativa  NVARCHAR(260)  NOT NULL CONSTRAINT UQ_archivo_ruta UNIQUE,
    formato        VARCHAR(10)    NOT NULL,   -- CSV | JSONL
    codepage       VARCHAR(10)    NOT NULL,   -- 65001 = UTF-8 | 1252 = latin-1
    filas_esperadas BIGINT        NULL,
    monto_esperado DECIMAL(19,2)  NULL,      -- suma de sales_dollars (solo ventas)
    sha256         CHAR(64)       NULL,
    fecha_extraccion DATE         NULL,
    descripcion    NVARCHAR(400)  NULL,
    activo         BIT            NOT NULL CONSTRAINT DF_archivo_activo DEFAULT 1,
    CONSTRAINT CK_archivo_formato CHECK (formato IN ('CSV','JSONL'))
);
GO

IF OBJECT_ID(N'control.ejecucion_paso', N'U') IS NULL
CREATE TABLE control.ejecucion_paso (
    paso_id            BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_ejecucion_paso PRIMARY KEY,
    lote_id            INT            NOT NULL CONSTRAINT FK_paso_lote REFERENCES control.lote_carga(lote_id),
    capa               VARCHAR(10)    NOT NULL,
    procedimiento      NVARCHAR(128)  NOT NULL,
    objeto_destino     NVARCHAR(128)  NOT NULL,
    inicio             DATETIME2(3)   NOT NULL,
    fin                DATETIME2(3)   NOT NULL CONSTRAINT DF_paso_fin DEFAULT SYSDATETIME(),
    filas_leidas       BIGINT         NULL,
    filas_insertadas   BIGINT         NULL,
    filas_actualizadas BIGINT         NULL,
    filas_sin_cambio   BIGINT         NULL,
    filas_rechazadas   BIGINT         NULL,
    monto_origen       DECIMAL(19,2)  NULL,
    monto_destino      DECIMAL(19,2)  NULL,
    estado             VARCHAR(12)    NOT NULL CONSTRAINT DF_paso_estado DEFAULT 'EXITOSO',
    mensaje            NVARCHAR(4000) NULL,
    duracion_seg AS (CONVERT(DECIMAL(10,1), DATEDIFF(MILLISECOND, inicio, fin) / 1000.0))
);
GO

/* Cifras de control por tramo: origen = rechazadas + filtradas por alcance + destino (filas y montos). */
IF OBJECT_ID(N'control.cifra_control', N'U') IS NULL
CREATE TABLE control.cifra_control (
    cifra_id         BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_cifra_control PRIMARY KEY,
    lote_id          INT            NOT NULL CONSTRAINT FK_cifra_lote REFERENCES control.lote_carga(lote_id),
    tramo            VARCHAR(20)    NOT NULL,   -- FUENTE->BRONCE | BRONCE->PLATA | PLATA->ORO
    entidad          NVARCHAR(60)   NOT NULL,
    filas_origen     BIGINT         NOT NULL,
    filas_rechazadas BIGINT         NOT NULL,
    filas_filtradas  BIGINT         NOT NULL CONSTRAINT DF_cifra_filtradas DEFAULT 0,  -- fuera del alcance (no son errores)
    filas_destino    BIGINT         NOT NULL,
    suma_origen      DECIMAL(19,2)  NULL,
    suma_rechazada   DECIMAL(19,2)  NULL,
    suma_destino     DECIMAL(19,2)  NULL,
    diferencia_filas AS (filas_origen - filas_rechazadas - filas_filtradas - filas_destino),
    diferencia_suma  AS (ISNULL(suma_origen,0) - ISNULL(suma_rechazada,0) - ISNULL(suma_destino,0)),
    registrado       DATETIME2(0)   NOT NULL CONSTRAINT DF_cifra_reg DEFAULT SYSDATETIME()
);
GO

IF OBJECT_ID(N'control.regla_calidad', N'U') IS NULL
CREATE TABLE control.regla_calidad (
    regla_id    VARCHAR(10)    NOT NULL CONSTRAINT PK_regla_calidad PRIMARY KEY,
    entidad     NVARCHAR(60)   NOT NULL,
    tipo        VARCHAR(12)    NOT NULL,   -- RECHAZO | CORRECCION | DUPLICADO | ADVERTENCIA
    descripcion NVARCHAR(400)  NOT NULL,
    accion      NVARCHAR(400)  NOT NULL,
    CONSTRAINT CK_regla_tipo CHECK (tipo IN ('RECHAZO','CORRECCION','DUPLICADO','ADVERTENCIA','FILTRO'))
);
GO

/* Una fila por registro rechazado (o descartado como duplicado), con la fila original en JSON. */
IF OBJECT_ID(N'control.rechazo', N'U') IS NULL
CREATE TABLE control.rechazo (
    rechazo_id      BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_rechazo PRIMARY KEY,
    lote_id         INT            NOT NULL CONSTRAINT FK_rechazo_lote REFERENCES control.lote_carga(lote_id),
    entidad         NVARCHAR(60)   NOT NULL,
    regla_id        VARCHAR(10)    NOT NULL CONSTRAINT FK_rechazo_regla REFERENCES control.regla_calidad(regla_id),
    archivo_origen  NVARCHAR(260)  NULL,
    fila_origen     BIGINT         NULL,
    clave_origen    NVARCHAR(200)  NULL,
    valor_observado NVARCHAR(400)  NULL,
    monto           DECIMAL(19,2)  NULL,
    registro_json   NVARCHAR(MAX)  NULL,
    registrado      DATETIME2(0)   NOT NULL CONSTRAINT DF_rechazo_reg DEFAULT SYSDATETIME()
);
GO

/* Bitácora de transformaciones: cuántas filas tocó cada regla de corrección por lote. */
IF OBJECT_ID(N'control.bitacora_transformacion', N'U') IS NULL
CREATE TABLE control.bitacora_transformacion (
    bitacora_id     BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_bitacora PRIMARY KEY,
    lote_id         INT            NOT NULL CONSTRAINT FK_bitacora_lote REFERENCES control.lote_carga(lote_id),
    entidad         NVARCHAR(60)   NOT NULL,
    regla_id        VARCHAR(10)    NOT NULL CONSTRAINT FK_bitacora_regla REFERENCES control.regla_calidad(regla_id),
    filas_afectadas BIGINT         NOT NULL,
    detalle         NVARCHAR(400)  NULL,
    registrado      DATETIME2(0)   NOT NULL CONSTRAINT DF_bitacora_reg DEFAULT SYSDATETIME()
);
GO

IF OBJECT_ID(N'control.error_carga', N'U') IS NULL
CREATE TABLE control.error_carga (
    error_id      BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_error_carga PRIMARY KEY,
    lote_id       INT            NULL,
    procedimiento NVARCHAR(128)  NULL,
    numero        INT            NULL,
    severidad     INT            NULL,
    linea         INT            NULL,
    mensaje       NVARCHAR(4000) NULL,
    registrado    DATETIME2(0)   NOT NULL CONSTRAINT DF_error_reg DEFAULT SYSDATETIME()
);
GO
PRINT N'Tablas de control listas.';
GO

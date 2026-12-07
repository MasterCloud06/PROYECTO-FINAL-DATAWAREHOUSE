/* =====================================================================
   ÁMBAR · INF432 · 01_bronze/01_tablas_bronze.sql
   Capa Bronce: una tabla por fuente, columnas de origen como texto
   (NVARCHAR) para conservar el valor exacto recibido (ceros a la
   izquierda, formatos de fecha y número, vacíos), más metadatos de
   trazabilidad: lote, archivo, fila del archivo y momento de carga.

   Los metadatos se completan con DEFAULT leyendo SESSION_CONTEXT, que el
   procedimiento de carga fija antes de cada BULK INSERT. Así el BULK
   INSERT escribe directo en la tabla a través de una vista con las
   columnas de la fuente, sin pasar por tablas intermedias.
   ===================================================================== */
USE DW_AMBAR;
GO

/* ---------- 1. Ventas (Iowa Liquor Sales, CSV UTF-8, 23 columnas) ---------- */
IF OBJECT_ID(N'bronze.iowa_ventas', N'U') IS NULL
CREATE TABLE bronze.iowa_ventas (
    bronze_id           BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_bronze_iowa_ventas PRIMARY KEY,
    invoice_id          NVARCHAR(50)  NULL,
    ordered_on          NVARCHAR(30)  NULL,
    store_no            NVARCHAR(20)  NULL,
    store_name          NVARCHAR(200) NULL,
    store_address       NVARCHAR(200) NULL,
    store_city          NVARCHAR(100) NULL,
    store_zip_code      NVARCHAR(20)  NULL,
    county_fips_code    NVARCHAR(10)  NULL,
    county_name         NVARCHAR(60)  NULL,
    category_code       NVARCHAR(20)  NULL,
    category_name       NVARCHAR(100) NULL,
    vendor_number       NVARCHAR(20)  NULL,
    vendor_name         NVARCHAR(200) NULL,
    item_no             NVARCHAR(20)  NULL,
    im_desc             NVARCHAR(300) NULL,
    pack                NVARCHAR(20)  NULL,
    bottle_volume_ml    NVARCHAR(30)  NULL,
    state_bottle_cost   NVARCHAR(30)  NULL,
    state_bottle_retail NVARCHAR(30)  NULL,
    sales_bottles       NVARCHAR(30)  NULL,
    sales_dollars       NVARCHAR(30)  NULL,
    sales_liters        NVARCHAR(30)  NULL,
    sales_gallons       NVARCHAR(30)  NULL,
    -- trazabilidad
    lote_id             INT           NOT NULL CONSTRAINT DF_bv_lote    DEFAULT (CONVERT(INT, SESSION_CONTEXT(N'lote_id'))),
    archivo_id          INT           NOT NULL CONSTRAINT DF_bv_archivo DEFAULT (CONVERT(INT, SESSION_CONTEXT(N'archivo_id'))),
    fecha_extraccion    DATE          NOT NULL CONSTRAINT DF_bv_fext    DEFAULT (CONVERT(DATE, SESSION_CONTEXT(N'fecha_extraccion'))),
    cargado_en          DATETIME2(0)  NOT NULL CONSTRAINT DF_bv_carga   DEFAULT (SYSDATETIME())
);
GO
CREATE OR ALTER VIEW bronze.vw_bulk_iowa_ventas AS
SELECT invoice_id, ordered_on, store_no, store_name, store_address, store_city, store_zip_code,
       county_fips_code, county_name, category_code, category_name, vendor_number, vendor_name,
       item_no, im_desc, pack, bottle_volume_ml, state_bottle_cost, state_bottle_retail,
       sales_bottles, sales_dollars, sales_liters, sales_gallons
FROM bronze.iowa_ventas;
GO

/* ---------- 2. Productos (Iowa Liquor Products, JSON Lines) ----------
   Se guarda cada línea JSON completa, sin interpretar: Plata la valida
   (ISJSON) y la descompone con JSON_VALUE.                              */
IF OBJECT_ID(N'bronze.iowa_productos_json', N'U') IS NULL
CREATE TABLE bronze.iowa_productos_json (
    bronze_id        BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_bronze_iowa_productos PRIMARY KEY,
    documento_json   NVARCHAR(MAX) NULL,
    lote_id          INT          NOT NULL CONSTRAINT DF_bp_lote    DEFAULT (CONVERT(INT, SESSION_CONTEXT(N'lote_id'))),
    archivo_id       INT          NOT NULL CONSTRAINT DF_bp_archivo DEFAULT (CONVERT(INT, SESSION_CONTEXT(N'archivo_id'))),
    fecha_extraccion DATE         NOT NULL CONSTRAINT DF_bp_fext    DEFAULT (CONVERT(DATE, SESSION_CONTEXT(N'fecha_extraccion'))),
    cargado_en       DATETIME2(0) NOT NULL CONSTRAINT DF_bp_carga   DEFAULT (SYSDATETIME())
);
GO
CREATE OR ALTER VIEW bronze.vw_bulk_iowa_productos_json AS
SELECT documento_json FROM bronze.iowa_productos_json;
GO

/* ---------- 3. Tiendas (Iowa Liquor Stores, CSV UTF-8 con geometría WKT) ---------- */
IF OBJECT_ID(N'bronze.iowa_tiendas', N'U') IS NULL
CREATE TABLE bronze.iowa_tiendas (
    bronze_id        BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_bronze_iowa_tiendas PRIMARY KEY,
    store            NVARCHAR(20)  NULL,
    name             NVARCHAR(200) NULL,
    store_status     NVARCHAR(10)  NULL,
    address          NVARCHAR(200) NULL,
    city             NVARCHAR(100) NULL,
    state            NVARCHAR(10)  NULL,
    zip_code         NVARCHAR(20)  NULL,
    store_address    NVARCHAR(200) NULL,
    report_date      NVARCHAR(30)  NULL,
    lote_id          INT          NOT NULL CONSTRAINT DF_bt_lote    DEFAULT (CONVERT(INT, SESSION_CONTEXT(N'lote_id'))),
    archivo_id       INT          NOT NULL CONSTRAINT DF_bt_archivo DEFAULT (CONVERT(INT, SESSION_CONTEXT(N'archivo_id'))),
    fecha_extraccion DATE         NOT NULL CONSTRAINT DF_bt_fext    DEFAULT (CONVERT(DATE, SESSION_CONTEXT(N'fecha_extraccion'))),
    cargado_en       DATETIME2(0) NOT NULL CONSTRAINT DF_bt_carga   DEFAULT (SYSDATETIME())
);
GO
CREATE OR ALTER VIEW bronze.vw_bulk_iowa_tiendas AS
SELECT store, name, store_status, address, city, state, zip_code, store_address, report_date
FROM bronze.iowa_tiendas;
GO

/* ---------- 4. Población por condado (U.S. Census Bureau, CSV latin-1, 99 columnas) ----------
   Formato ancho: un año por columna (POPESTIMATE2020..2025, BIRTHS..., etc.).
   Se guardan las 99 columnas tal como vienen; Plata filtra Iowa y despivota. */
IF OBJECT_ID(N'bronze.censo_poblacion', N'U') IS NULL
CREATE TABLE bronze.censo_poblacion (
    bronze_id BIGINT IDENTITY(1,1) NOT NULL CONSTRAINT PK_bronze_censo PRIMARY KEY,
    SUMLEV                     NVARCHAR(100) NULL,
    REGION                     NVARCHAR(100) NULL,
    DIVISION                   NVARCHAR(100) NULL,
    STATE                      NVARCHAR(100) NULL,
    COUNTY                     NVARCHAR(100) NULL,
    STNAME                     NVARCHAR(100) NULL,
    CTYNAME                    NVARCHAR(100) NULL,
    ESTIMATESBASE2020          NVARCHAR(100) NULL,
    POPESTIMATE2020            NVARCHAR(100) NULL,
    POPESTIMATE2021            NVARCHAR(100) NULL,
    POPESTIMATE2022            NVARCHAR(100) NULL,
    POPESTIMATE2023            NVARCHAR(100) NULL,
    POPESTIMATE2024            NVARCHAR(100) NULL,
    POPESTIMATE2025            NVARCHAR(100) NULL,
    NPOPCHG2020                NVARCHAR(100) NULL,
    NPOPCHG2021                NVARCHAR(100) NULL,
    NPOPCHG2022                NVARCHAR(100) NULL,
    NPOPCHG2023                NVARCHAR(100) NULL,
    NPOPCHG2024                NVARCHAR(100) NULL,
    NPOPCHG2025                NVARCHAR(100) NULL,
    BIRTHS2020                 NVARCHAR(100) NULL,
    BIRTHS2021                 NVARCHAR(100) NULL,
    BIRTHS2022                 NVARCHAR(100) NULL,
    BIRTHS2023                 NVARCHAR(100) NULL,
    BIRTHS2024                 NVARCHAR(100) NULL,
    BIRTHS2025                 NVARCHAR(100) NULL,
    DEATHS2020                 NVARCHAR(100) NULL,
    DEATHS2021                 NVARCHAR(100) NULL,
    DEATHS2022                 NVARCHAR(100) NULL,
    DEATHS2023                 NVARCHAR(100) NULL,
    DEATHS2024                 NVARCHAR(100) NULL,
    DEATHS2025                 NVARCHAR(100) NULL,
    NATURALCHG2020             NVARCHAR(100) NULL,
    NATURALCHG2021             NVARCHAR(100) NULL,
    NATURALCHG2022             NVARCHAR(100) NULL,
    NATURALCHG2023             NVARCHAR(100) NULL,
    NATURALCHG2024             NVARCHAR(100) NULL,
    NATURALCHG2025             NVARCHAR(100) NULL,
    INTERNATIONALMIG2020       NVARCHAR(100) NULL,
    INTERNATIONALMIG2021       NVARCHAR(100) NULL,
    INTERNATIONALMIG2022       NVARCHAR(100) NULL,
    INTERNATIONALMIG2023       NVARCHAR(100) NULL,
    INTERNATIONALMIG2024       NVARCHAR(100) NULL,
    INTERNATIONALMIG2025       NVARCHAR(100) NULL,
    DOMESTICMIG2020            NVARCHAR(100) NULL,
    DOMESTICMIG2021            NVARCHAR(100) NULL,
    DOMESTICMIG2022            NVARCHAR(100) NULL,
    DOMESTICMIG2023            NVARCHAR(100) NULL,
    DOMESTICMIG2024            NVARCHAR(100) NULL,
    DOMESTICMIG2025            NVARCHAR(100) NULL,
    NETMIG2020                 NVARCHAR(100) NULL,
    NETMIG2021                 NVARCHAR(100) NULL,
    NETMIG2022                 NVARCHAR(100) NULL,
    NETMIG2023                 NVARCHAR(100) NULL,
    NETMIG2024                 NVARCHAR(100) NULL,
    NETMIG2025                 NVARCHAR(100) NULL,
    RESIDUAL2020               NVARCHAR(100) NULL,
    RESIDUAL2021               NVARCHAR(100) NULL,
    RESIDUAL2022               NVARCHAR(100) NULL,
    RESIDUAL2023               NVARCHAR(100) NULL,
    RESIDUAL2024               NVARCHAR(100) NULL,
    RESIDUAL2025               NVARCHAR(100) NULL,
    GQESTIMATESBASE2020        NVARCHAR(100) NULL,
    GQESTIMATES2020            NVARCHAR(100) NULL,
    GQESTIMATES2021            NVARCHAR(100) NULL,
    GQESTIMATES2022            NVARCHAR(100) NULL,
    GQESTIMATES2023            NVARCHAR(100) NULL,
    GQESTIMATES2024            NVARCHAR(100) NULL,
    GQESTIMATES2025            NVARCHAR(100) NULL,
    RBIRTH2021                 NVARCHAR(100) NULL,
    RBIRTH2022                 NVARCHAR(100) NULL,
    RBIRTH2023                 NVARCHAR(100) NULL,
    RBIRTH2024                 NVARCHAR(100) NULL,
    RBIRTH2025                 NVARCHAR(100) NULL,
    RDEATH2021                 NVARCHAR(100) NULL,
    RDEATH2022                 NVARCHAR(100) NULL,
    RDEATH2023                 NVARCHAR(100) NULL,
    RDEATH2024                 NVARCHAR(100) NULL,
    RDEATH2025                 NVARCHAR(100) NULL,
    RNATURALCHG2021            NVARCHAR(100) NULL,
    RNATURALCHG2022            NVARCHAR(100) NULL,
    RNATURALCHG2023            NVARCHAR(100) NULL,
    RNATURALCHG2024            NVARCHAR(100) NULL,
    RNATURALCHG2025            NVARCHAR(100) NULL,
    RINTERNATIONALMIG2021      NVARCHAR(100) NULL,
    RINTERNATIONALMIG2022      NVARCHAR(100) NULL,
    RINTERNATIONALMIG2023      NVARCHAR(100) NULL,
    RINTERNATIONALMIG2024      NVARCHAR(100) NULL,
    RINTERNATIONALMIG2025      NVARCHAR(100) NULL,
    RDOMESTICMIG2021           NVARCHAR(100) NULL,
    RDOMESTICMIG2022           NVARCHAR(100) NULL,
    RDOMESTICMIG2023           NVARCHAR(100) NULL,
    RDOMESTICMIG2024           NVARCHAR(100) NULL,
    RDOMESTICMIG2025           NVARCHAR(100) NULL,
    RNETMIG2021                NVARCHAR(100) NULL,
    RNETMIG2022                NVARCHAR(100) NULL,
    RNETMIG2023                NVARCHAR(100) NULL,
    RNETMIG2024                NVARCHAR(100) NULL,
    RNETMIG2025                NVARCHAR(100) NULL,
    lote_id          INT          NOT NULL CONSTRAINT DF_bc_lote    DEFAULT (CONVERT(INT, SESSION_CONTEXT(N'lote_id'))),
    archivo_id       INT          NOT NULL CONSTRAINT DF_bc_archivo DEFAULT (CONVERT(INT, SESSION_CONTEXT(N'archivo_id'))),
    fecha_extraccion DATE         NOT NULL CONSTRAINT DF_bc_fext    DEFAULT (CONVERT(DATE, SESSION_CONTEXT(N'fecha_extraccion'))),
    cargado_en       DATETIME2(0) NOT NULL CONSTRAINT DF_bc_carga   DEFAULT (SYSDATETIME())
);
GO
CREATE OR ALTER VIEW bronze.vw_bulk_censo_poblacion AS
SELECT SUMLEV, REGION, DIVISION, STATE, COUNTY, STNAME, CTYNAME, ESTIMATESBASE2020, POPESTIMATE2020, POPESTIMATE2021, POPESTIMATE2022, POPESTIMATE2023, POPESTIMATE2024, POPESTIMATE2025, NPOPCHG2020, NPOPCHG2021, NPOPCHG2022, NPOPCHG2023, NPOPCHG2024, NPOPCHG2025, BIRTHS2020, BIRTHS2021, BIRTHS2022, BIRTHS2023, BIRTHS2024, BIRTHS2025, DEATHS2020, DEATHS2021, DEATHS2022, DEATHS2023, DEATHS2024, DEATHS2025, NATURALCHG2020, NATURALCHG2021, NATURALCHG2022, NATURALCHG2023, NATURALCHG2024, NATURALCHG2025, INTERNATIONALMIG2020, INTERNATIONALMIG2021, INTERNATIONALMIG2022, INTERNATIONALMIG2023, INTERNATIONALMIG2024, INTERNATIONALMIG2025, DOMESTICMIG2020, DOMESTICMIG2021, DOMESTICMIG2022, DOMESTICMIG2023, DOMESTICMIG2024, DOMESTICMIG2025, NETMIG2020, NETMIG2021, NETMIG2022, NETMIG2023, NETMIG2024, NETMIG2025, RESIDUAL2020, RESIDUAL2021, RESIDUAL2022, RESIDUAL2023, RESIDUAL2024, RESIDUAL2025, GQESTIMATESBASE2020, GQESTIMATES2020, GQESTIMATES2021, GQESTIMATES2022, GQESTIMATES2023, GQESTIMATES2024, GQESTIMATES2025, RBIRTH2021, RBIRTH2022, RBIRTH2023, RBIRTH2024, RBIRTH2025, RDEATH2021, RDEATH2022, RDEATH2023, RDEATH2024, RDEATH2025, RNATURALCHG2021, RNATURALCHG2022, RNATURALCHG2023, RNATURALCHG2024, RNATURALCHG2025, RINTERNATIONALMIG2021, RINTERNATIONALMIG2022, RINTERNATIONALMIG2023, RINTERNATIONALMIG2024, RINTERNATIONALMIG2025, RDOMESTICMIG2021, RDOMESTICMIG2022, RDOMESTICMIG2023, RDOMESTICMIG2024, RDOMESTICMIG2025, RNETMIG2021, RNETMIG2022, RNETMIG2023, RNETMIG2024, RNETMIG2025
FROM bronze.censo_poblacion;
GO
PRINT N'Tablas de Bronce listas.';
GO

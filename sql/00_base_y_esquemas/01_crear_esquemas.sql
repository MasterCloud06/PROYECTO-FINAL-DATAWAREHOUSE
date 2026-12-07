/* =====================================================================
   ÁMBAR · INF432 · 01_crear_esquemas.sql
   Un esquema por capa y uno para el control de las cargas.
     bronze  : copia fiel de cada fuente (todo como texto)
     silver  : datos tipados, estandarizados y sin duplicados
     gold    : modelo dimensional (estrella), vistas y resultados de minería
     control : lotes, pasos, cifras de control, reglas y rechazos
   ===================================================================== */
USE DW_AMBAR;
GO
IF SCHEMA_ID(N'bronze')  IS NULL EXEC (N'CREATE SCHEMA bronze AUTHORIZATION dbo;');
IF SCHEMA_ID(N'silver')  IS NULL EXEC (N'CREATE SCHEMA silver AUTHORIZATION dbo;');
IF SCHEMA_ID(N'gold')    IS NULL EXEC (N'CREATE SCHEMA gold AUTHORIZATION dbo;');
IF SCHEMA_ID(N'control') IS NULL EXEC (N'CREATE SCHEMA control AUTHORIZATION dbo;');
GO
PRINT N'Esquemas bronze, silver, gold y control listos.';
GO

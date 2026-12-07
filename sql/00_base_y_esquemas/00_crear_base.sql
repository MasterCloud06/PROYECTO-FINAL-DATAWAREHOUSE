/* =====================================================================
   ÁMBAR · INF432 · 00_crear_base.sql
   Crea la base del data warehouse si no existe.
   Modo de recuperación SIMPLE: el DW se reconstruye desde las fuentes,
   no necesita copias de registro para recuperación punto en el tiempo.
   ===================================================================== */
USE master;
GO
IF DB_ID(N'DW_AMBAR') IS NULL
    CREATE DATABASE DW_AMBAR;
GO
ALTER DATABASE DW_AMBAR SET RECOVERY SIMPLE;
GO
USE DW_AMBAR;
GO
PRINT N'Base DW_AMBAR lista.';
GO

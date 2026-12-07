/* =====================================================================
   ÁMBAR · INF432 · ejecutar_todo.sql
   Reconstruye el data warehouse DW_AMBAR desde una instancia vacía y
   ejecuta una carga completa (Fuente → Bronce → Plata → Oro).
   Re-ejecutable: sobre una base existente solo crea lo que falta,
   actualiza procedimientos y vistas, y vuelve a cargar sin duplicar.

   Ejecutar desde la RAÍZ del repositorio (las rutas :r son relativas),
   con sqlcmd y autenticación integrada de Windows. En PowerShell:
       $env:RUTA_DATOS = "$PWD\data\raw"
       sqlcmd -S .\SQLEXPRESS -E -b -f 65001 -i sql\ejecutar_todo.sql

   sqlcmd toma la variable de script $(RUTA_DATOS) de la variable de
   entorno del mismo nombre; así funciona aunque la ruta tenga espacios
   (con -v RUTA_DATOS=... una ruta con espacios se rechaza).
   RUTA_DATOS es la carpeta data\raw tal como la ve el servicio de
   SQL Server (BULK INSERT lee los archivos desde el servidor).
   ===================================================================== */
:on error exit

/* 1. Base, esquemas y control */
:r sql/00_base_y_esquemas/00_crear_base.sql
:r sql/00_base_y_esquemas/01_crear_esquemas.sql
:r sql/00_base_y_esquemas/02_tablas_control.sql
:r sql/00_base_y_esquemas/03_procedimientos_control.sql

/* 2. Bronce: tablas crudas, vistas de carga y un procedimiento por fuente */
:r sql/01_bronze/01_tablas_bronze.sql
:r sql/01_bronze/02_usp_bronze.sql

/* 3. Plata: tablas limpias, reglas de calidad, referencias y procedimiento único */
:r sql/02_silver/01_tablas_silver.sql
:r sql/02_silver/02_reglas_y_referencias.sql
:r sql/02_silver/03_usp_cargar_plata.sql

/* 4. Oro: modelo dimensional, calendario, miembros desconocidos, carga, vistas y diccionario */
:r sql/03_gold/01_tablas_gold.sql
:r sql/03_gold/02_usp_dim_fecha.sql
:r sql/03_gold/03_miembros_y_semillas.sql
:r sql/03_gold/04_usp_cargar_oro.sql
:r sql/03_gold/05_vistas.sql
:r sql/03_gold/06_diccionario.sql

/* 5. Procedimiento maestro (llama a las tres capas) */
:r sql/00_base_y_esquemas/04_usp_carga_completa.sql

/* 6. Carga completa */
USE DW_AMBAR;
GO
EXEC control.usp_configurar_ruta_datos N'$(RUTA_DATOS)';
GO
DECLARE @lote INT;
EXEC control.usp_carga_completa @tipo = 'COMPLETA', @lote_id = @lote OUTPUT;

SELECT lote_id, tipo, estado, inicio, fin, mensaje FROM control.lote_carga WHERE lote_id = @lote;
SELECT tramo, entidad, filas_origen, filas_rechazadas, filas_filtradas, filas_destino, diferencia_filas,
       suma_origen, suma_rechazada, suma_destino, diferencia_suma, resultado
FROM control.vw_cifras_control WHERE lote_id = @lote ORDER BY cifra_id;
GO

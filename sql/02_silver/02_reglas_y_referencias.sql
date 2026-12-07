/* =====================================================================
   ÁMBAR · INF432 · 02_silver/02_reglas_y_referencias.sql
   Catálogo de reglas de calidad (control.regla_calidad) y datos de
   referencia de Plata. Cada regla nace de un hallazgo del perfilado
   (data/perfilar_fuentes.py → data/processed/perfilado_fuentes.md).
   Re-ejecutable: MERGE por clave.
   ===================================================================== */
USE DW_AMBAR;
GO

MERGE control.regla_calidad AS t
USING (VALUES
 ('V-DUP-01','VENTAS','DUPLICADO',
  N'Fila idéntica en sus 23 columnas a otra ya leída: la fuente publicó 126 días completos dos veces (oct-dic 2021, nov-dic 2022 y oct-dic 2025).',
  N'Se conserva la primera aparición (menor bronze_id); cada copia se registra en control.rechazo y no pasa a Plata.'),
 ('V-REC-01','VENTAS','RECHAZO', N'Fecha vacía, no convertible (aaaa-mm-dd) o posterior a la fecha de extracción del archivo.', N'Se rechaza la fila.'),
 ('V-REC-02','VENTAS','RECHAZO', N'Número de tienda vacío o no numérico.', N'Se rechaza la fila.'),
 ('V-REC-03','VENTAS','RECHAZO', N'Producto, descripción, código o nombre de categoría vacíos.', N'Se rechaza la fila.'),
 ('V-REC-04','VENTAS','RECHAZO',
  N'Botellas o importe no numéricos, en cero, con signos distintos o incoherentes con el documento (RINV = devolución con cantidades negativas).',
  N'Se rechaza la fila.'),
 ('V-REC-05','VENTAS','RECHAZO', N'Volumen de botella o pack no numérico o menor o igual a cero.', N'Se rechaza la fila.'),
 ('V-REC-06','VENTAS','RECHAZO', N'Formato de factura no reconocido (no es INV/RINV de 11 dígitos ni INV/RINV de 1 a 7 dígitos).', N'Se rechaza la fila.'),
 ('V-COR-01','VENTAS','CORRECCION',
  N'Textos con espacios sobrantes o dobles y puntuación en direcciones.',
  N'TRIM, espacios simples y MAYÚSCULAS; en direcciones se quitan puntos y comas y se abrevian sufijos USPS (STREET→ST, COURT→CT, DRIVE→DR, AVENUE→AVE, ROAD→RD...).'),
 ('V-COR-02','VENTAS','CORRECCION', N'Variantes de una misma ciudad o dirección (LONETREE, MORMAN TREK).', N'Se reemplazan por el valor estándar de silver.ref_equivalencia.'),
 ('V-COR-03','VENTAS','CORRECCION',
  N'Dirección, ciudad, código postal y condado vacíos en líneas de tiendas conocidas (933 filas de 3 tiendas).',
  N'Se imputan con la línea anterior más cercana de la misma tienda (si no hay, la siguiente); en último caso, con el registro oficial de tiendas.'),
 ('V-COR-04','VENTAS','CORRECCION',
  N'Litros publicados redondeados a entero en 2025-2026 (difieren en más de 0,01 L de botellas × volumen).',
  N'Se recalcula litros = botellas × volumen_ml / 1000; el valor publicado se guarda en litros_fuente.'),
 ('V-COR-05','VENTAS','CORRECCION', N'Números de tienda y proveedor con ceros a la izquierda en el sistema nuevo (010807 frente a 10807).', N'Se convierten a entero para que coincidan entre periodos y con el registro de tiendas.'),
 ('V-COR-06','VENTAS','CORRECCION', N'Un mismo código de categoría con nombre en singular y en plural.', N'Se usa el nombre más frecuente del código (empate: el más largo).'),
 ('V-COR-07','VENTAS','CORRECCION', N'Proveedor vacío en una línea.', N'Se imputa con el proveedor del mismo producto en el catálogo oficial; si no existe queda NULL (miembro desconocido en Oro).'),
 ('V-COR-08','VENTAS','CORRECCION', N'Devoluciones (facturas RINV) con cantidades negativas.', N'Se conservan con su signo y es_devolucion = 1 para que los totales netos cuadren con la fuente.'),
 ('V-ADV-01','VENTAS','ADVERTENCIA',
  N'Importe distinto de botellas × precio minorista publicado (más de 0,01 USD); precio y costo solo existen desde 2025-07-01.',
  N'Se conserva el importe facturado de la fuente (cifra oficial); solo se cuenta.'),
 ('V-ADV-02','VENTAS','ADVERTENCIA', N'Pedido registrado en sábado o domingo.', N'Se conserva; solo se cuenta.'),
 ('V-ADV-03','VENTAS','ADVERTENCIA', N'Producto vendido que no figura en el catálogo vigente.', N'Se conserva; sus atributos de catálogo quedan NULL.'),
 ('P-REC-01','PRODUCTOS','RECHAZO', N'Documento JSON inválido o sin item_no.', N'Se rechaza el documento.'),
 ('P-DUP-01','PRODUCTOS','DUPLICADO',
  N'item_no repetido en el catálogo (el mismo producto listado en varias categorías).',
  N'Se conserva una fila por producto: primero la categoría distinta de TEMPORARY & SPECIALTY PACKAGES, luego la fecha de alta más reciente y la categoría en orden alfabético; el resto a control.rechazo.'),
 ('P-COR-01','PRODUCTOS','CORRECCION', N'Textos con espacios dobles y mayúsculas mezcladas; números y fechas como texto.', N'TRIM, espacios simples, MAYÚSCULAS; conversión a INT, DECIMAL y DATE; proveedor a entero.'),
 ('T-REC-01','TIENDAS','RECHAZO', N'Número de tienda vacío, no numérico o repetido.', N'Se rechaza la fila.'),
 ('T-COR-01','TIENDAS','CORRECCION', N'Número de tienda con ceros a la izquierda.', N'Se convierte a entero; el código original se guarda en tienda_codigo_fuente.'),
 ('T-COR-02','TIENDAS','CORRECCION', N'Ubicación en texto WKT POINT(longitud latitud); una vacía.', N'Se separa en latitud y longitud DECIMAL(9,6); vacía o fuera de rango queda NULL.'),
 ('T-COR-03','TIENDAS','CORRECCION', N'Textos en mayúsculas y minúsculas mezcladas.', N'TRIM, espacios simples, MAYÚSCULAS y reglas de dirección de V-COR-01.'),
 ('C-FIL-01','CENSO','FILTRO', N'Filas de otros estados y del total estatal (SUMLEV distinto de 050).', N'Se excluyen por alcance (no son errores): solo condados de Iowa.'),
 ('C-REC-01','CENSO','RECHAZO', N'Estimación de población no numérica.', N'Se rechaza la celda condado-año.'),
 ('C-COR-01','CENSO','CORRECCION',
  N'Formato ancho (una columna por año) y FIPS separado en estado y condado.',
  N'Se despivota a condado × año, FIPS = STATE + COUNTY y nombre sin el sufijo County, en MAYÚSCULAS.')
) AS s (regla_id, entidad, tipo, descripcion, accion)
ON t.regla_id = s.regla_id
WHEN MATCHED THEN UPDATE SET entidad = s.entidad, tipo = s.tipo, descripcion = s.descripcion, accion = s.accion
WHEN NOT MATCHED THEN INSERT (regla_id, entidad, tipo, descripcion, accion)
                      VALUES (s.regla_id, s.entidad, s.tipo, s.descripcion, s.accion);
GO

MERGE silver.ref_equivalencia AS t
USING (VALUES
 ('CIUDAD',    N'LONETREE',             N'LONE TREE',
  N'Variante sin espacio; el registro oficial de tiendas y el Censo usan Lone Tree.'),
 ('DIRECCION', N'955 MORMAN TREK BLVD', N'955 MORMON TREK BLVD',
  N'Error de digitación: la vía de Iowa City es Mormon Trek Blvd (así figura desde 2022-06 en la misma tienda).')
) AS s (dominio, valor_origen, valor_estandar, justificacion)
ON t.dominio = s.dominio AND t.valor_origen = s.valor_origen
WHEN MATCHED THEN UPDATE SET valor_estandar = s.valor_estandar, justificacion = s.justificacion
WHEN NOT MATCHED THEN INSERT VALUES (s.dominio, s.valor_origen, s.valor_estandar, s.justificacion);
GO

/* Canal de venta: clasificación propia por patrón del nombre comercial; lo no reconocido queda 'Otro'. */
MERGE silver.ref_canal_tienda AS t
USING (VALUES
 (N'HY-VEE DRUGSTORE%',        10, N'HY-VEE',              N'Farmacia'),
 (N'HY-VEE FAST AND FRESH%',   11, N'HY-VEE',              N'Conveniencia y combustible'),
 (N'HY-VEE GAS%',              12, N'HY-VEE',              N'Conveniencia y combustible'),
 (N'HY-VEE WINE AND SPIRITS%', 13, N'HY-VEE',              N'Licorería y tabaco'),
 (N'HY-VEE%',                  19, N'HY-VEE',              N'Supermercado'),
 (N'FAREWAY%',                 20, N'FAREWAY',             N'Supermercado'),
 (N'WAL-MART%',                21, N'WALMART',             N'Hipermercado y club'),
 (N'TARGET%',                  22, N'TARGET',              N'Hipermercado y club'),
 (N'COSTCO%',                  23, N'COSTCO',              N'Hipermercado y club'),
 (N'CVS%',                     30, N'CVS',                 N'Farmacia'),
 (N'WALGREENS%',               31, N'WALGREENS',           N'Farmacia'),
 (N'HARTIG DRUG%',             32, N'HARTIG DRUG',         N'Farmacia'),
 (N'CASEY''S%',                40, N'CASEY''S',            N'Conveniencia y combustible'),
 (N'KUM & GO%',                41, N'KUM & GO',            N'Conveniencia y combustible'),
 (N'KWIK STAR%',               42, N'KWIK STAR',           N'Conveniencia y combustible'),
 (N'MAVERIK%',                 43, N'MAVERIK',             N'Conveniencia y combustible'),
 (N'THE DEPOT%',               44, N'THE DEPOT',           N'Conveniencia y combustible'),
 (N'URBAN FUEL%',              45, N'URBAN FUEL',          N'Conveniencia y combustible'),
 (N'%BP /%',                   46, N'BP',                  N'Conveniencia y combustible'),
 (N'%BP',                      47, N'BP',                  N'Conveniencia y combustible'),
 (N'SMOKIN%JOE%',              50, N'SMOKIN'' JOE''S',     N'Licorería y tabaco'),
 (N'TOBACCO OUTLET PLUS%',     51, N'TOBACCO OUTLET PLUS', N'Licorería y tabaco'),
 (N'%CROWN LIQUOR%',           52, N'THE CROWN LIQUOR',    N'Licorería y tabaco'),
 (N'GOPUFF%',                  60, N'GOPUFF',              N'Reparto a domicilio'),
 (N'%(ET)%',                   70, N'PRODUCTOR LOCAL',     N'Productor local'),
 (N'%VINEYARD%',               71, N'PRODUCTOR LOCAL',     N'Productor local'),
 (N'%DISTILLERY%',             72, N'PRODUCTOR LOCAL',     N'Productor local'),
 (N'%LIQUOR%',                 80, N'INDEPENDIENTE',       N'Licorería y tabaco'),
 (N'%SPIRITS%',                81, N'INDEPENDIENTE',       N'Licorería y tabaco'),
 (N'%TOBACCO%',                82, N'INDEPENDIENTE',       N'Licorería y tabaco'),
 (N'%SMOKE%',                  83, N'INDEPENDIENTE',       N'Licorería y tabaco'),
 (N'%CELLAR%',                 84, N'INDEPENDIENTE',       N'Licorería y tabaco'),
 (N'BOOTLEGGING%',             85, N'INDEPENDIENTE',       N'Licorería y tabaco'),
 (N'%MART%',                   90, N'INDEPENDIENTE',       N'Conveniencia y combustible'),
 (N'%FAST BREAK%',             91, N'INDEPENDIENTE',       N'Conveniencia y combustible'),
 (N'%STATION%',                92, N'INDEPENDIENTE',       N'Conveniencia y combustible'),
 (N'%MIGHTY SHOP%',            93, N'INDEPENDIENTE',       N'Conveniencia y combustible'),
 (N'%GROCERY%',                95, N'INDEPENDIENTE',       N'Supermercado'),
 (N'%MARKET%',                 96, N'INDEPENDIENTE',       N'Supermercado')
) AS s (patron, prioridad, cadena, canal)
ON t.patron = s.patron
WHEN MATCHED THEN UPDATE SET prioridad = s.prioridad, cadena = s.cadena, canal = s.canal
WHEN NOT MATCHED THEN INSERT VALUES (s.patron, s.prioridad, s.cadena, s.canal)
WHEN NOT MATCHED BY SOURCE THEN DELETE;
GO

/* Familia: agrupa las 57 categorías del Estado en 9 familias comerciales; lo no reconocido es 'Especialidades y otros'. */
MERGE silver.ref_familia_categoria AS t
USING (VALUES
 (N'%LIQUEUR%',       10, N'Licores y cordiales'),
 (N'%CORDIAL%',       11, N'Licores y cordiales'),
 (N'%SCHNAPPS%',      12, N'Licores y cordiales'),
 (N'TRIPLE SEC%',     13, N'Licores y cordiales'),
 (N'COCKTAILS%',      20, N'Cócteles listos (RTD)'),
 (N'TEMPORARY%',      30, N'Especialidades y otros'),
 (N'SPECIAL ORDER%',  31, N'Especialidades y otros'),
 (N'%SPECIALTY%',     32, N'Especialidades y otros'),
 (N'NEUTRAL GRAIN%',  33, N'Especialidades y otros'),
 (N'%WHISK%',         40, N'Whisky'),
 (N'%BOURBON%',       41, N'Whisky'),
 (N'%SCOTCH%',        42, N'Whisky'),
 (N'%VODKA%',         50, N'Vodka'),
 (N'%RUM%',           60, N'Ron'),
 (N'%TEQUILA%',       70, N'Tequila y mezcal'),
 (N'MEZCAL%',         71, N'Tequila y mezcal'),
 (N'%GIN%',           80, N'Ginebra'),
 (N'%BRAND%',         90, N'Brandy')
) AS s (patron, prioridad, familia)
ON t.patron = s.patron
WHEN MATCHED THEN UPDATE SET prioridad = s.prioridad, familia = s.familia
WHEN NOT MATCHED THEN INSERT VALUES (s.patron, s.prioridad, s.familia)
WHEN NOT MATCHED BY SOURCE THEN DELETE;
GO
PRINT N'Reglas de calidad y referencias de Plata listas.';
GO

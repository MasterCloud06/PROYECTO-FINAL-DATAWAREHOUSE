# ÁMBAR · Guía de defensa oral (INF432 · Grupo Bruno-Cortez-Villarroel)

Documento interno del grupo. Formato de la defensa (enunciado, §7): **20 minutos** de exposición con las diapositivas, en la que todos los integrantes presentan una parte, y **10 minutos** de preguntas del docente a cualquier integrante sobre cualquier parte. El docente clona el repositorio en la etiqueta `entrega-final` y puede pedir que se ejecute en vivo la carga completa, una consulta, un notebook o que se actualicen los informes.

Todas las cifras de esta guía salen de la base `DW_AMBAR` (carga del 2026-12-06), de los notebooks ejecutados y de `docs/evidencias/`. Las notas del orador de cada diapositiva (`docs/INF432_PF_Bruno_Cortez_Villarroel_Diapositivas.pptx`) tienen el texto completo con su tiempo.

---

## 1. Reparto y guion (20:00)

El reparto sigue los roles de la diapositiva 2 y del Anexo A del informe: cada integrante presenta las diapositivas de su área y el aporte se reparte en partes iguales. El criterio «Defensa oral» se califica de forma individual y las preguntas pueden ir a cualquiera sobre cualquier parte, así que los tres estudian el proyecto completo (sección 3) y cada uno ensaya su bloque con cronómetro.

| Bloque | Diapositivas | Presenta | Tiempo | Acumulado |
|---|---|---|---:|---:|
| 1 · Problema, decisiones, arquitectura y fuentes | 1–6 | Jesus Anthony Bruno Stroebel | 5:45 | 5:45 |
| 2 · Capa Oro, ETL y consultas | 7–9 | Miguel Angel Cortez Aldana | 4:00 | 9:45 |
| 3 · Minería de datos | 10–14 | Fernando Kenji Villarroel Henzan | 6:30 | 16:15 |
| 2 · Power BI y recomendaciones | 15–16 | Miguel Angel Cortez Aldana | 2:45 | 19:00 |
| 1 · Cierre y preguntas | 17–18 | Jesus Anthony Bruno Stroebel | 1:00 | 20:00 |

Tiempo de exposición de cada integrante: 6:45, 6:45 y 6:30.

### Bloque 1 · Jesus Anthony Bruno Stroebel

1. **Portada (0:30).** ÁMBAR es un sistema de soporte a la decisión para la oficina regional que distribuye bebidas espirituosas a las tiendas del condado de Johnson (Iowa). La organización es un escenario; los datos son públicos y reales (2021-2026).
2. **Equipo (0:30).** Cada integrante dice en una frase de qué área es responsable y qué diapositivas presenta.
3. **Organización (1:00).** Hoy se planifica en hojas de cálculo copiando el mismo período del año anterior. Primer hallazgo: la fuente publica dos veces 126 días completos (70 947 líneas, USD 15,1 M), así que cualquier plan hecho sobre el extracto crudo está inflado un 10,3 %.
4. **Cuatro decisiones (1:15).** D1 despacho semanal (pronóstico), D2 nivel de servicio por tienda (segmentación), D3 surtido y compras (consultas OLAP) y D4 tiendas en riesgo (clasificación). Todo lo que sigue apunta a una de estas filas.
5. **Arquitectura (1:15).** Una base, `DW_AMBAR`, con un esquema por capa (`bronze`, `silver`, `gold`) y uno de `control`. Power BI y los cuatro notebooks leen solo Oro, y los notebooks escriben sus resultados de vuelta en Oro.
6. **Fuentes (1:15).** Cuatro fuentes de dos publicadores en tres formatos: 6 CSV de ventas (769 462 líneas), catálogo en JSON Lines (14 124), licencias en CSV con geometría WKT (3 122) y Censo en CSV latin-1 (3 195). Cada problema del perfilado se convirtió en una regla de calidad.

### Bloque 2 · Miguel Angel Cortez Aldana

7. **Modelo estrella (1:15).** El grano es la línea de factura: 698 515 filas en `gold.fact_ventas`. Hay SCD2 en producto (7 500 productos, 9 549 versiones), tienda (111 / 131) y proveedor (297 / 308), y miembro desconocido −1 en las 12 dimensiones. En total hay 7 hechos, 12 dimensiones y 4 vistas.
8. **ETL y cifras de control (1:30).** Cada carga deja 24 cifras de control. Los 70 947 duplicados y los 2 390 productos repetidos van a `control.rechazo` con la fila original en JSON. Hubo dos cargas completas seguidas (137 s y 134 s) con las mismas cifras, y la segunda no insertó ninguna fila en Oro.
9. **Consultas (1:15).** Seis consultas sobre Oro: cinco con ROLLUP o CUBE y las seis con funciones de ventana (LAG, RANK, SUM y AVG OVER). Crecen especialidades (+19,0 %), licores (+7,6 %) y whisky (+7,4 %); caen ginebra, tequila y cócteles listos. 637 productos (16,4 %) hacen el 80 % de la venta.

### Bloque 3 · Fernando Kenji Villarroel Henzan

10. **Prophet (1:15).** El modelo se entrenó con 256 semanas y se probó con las 52 siguientes. La validación cruzada con origen móvil (7 cortes de 13 semanas) eligió la configuración entre 48 combinaciones. El ciclo anual domina: pico en la semana ISO 35 (+7 125 L) y valle en la ISO 2 (−6 264 L). Los feriados no mejoraron el error.
11. **ARIMA (1:15).** El año tiene 52,18 semanas, así que la estacionalidad entra con Fourier (K = 7, elegido por AICc) y la dinámica con un ARIMA(3,0,0) con constante sobre los errores, sobre el logaritmo de los litros. Es una regresión armónica dinámica. Ljung-Box no muestra autocorrelación a 13 ni a 26 semanas.
12. **Comparación y plan (1:30).** En las 52 semanas de prueba, el WAPE es de 13,98 % para el ingenuo estacional, 15,26 % para Prophet y 15,61 % para ARIMA. Diebold-Mariano: p ≥ 0,77, así que las diferencias no son significativas. Con la regla fijada de antemano, el plan es 282 788 L para las 13 semanas del 30-11-2026 al 22-02-2027, con stock de seguridad tomado del intervalo de ARIMA, que tiene la cobertura mejor calibrada (96 %).
13. **k-means (1:15).** Tres segmentos entre 97 tiendas activas: 41 cuentas clave (86,5 % de la venta), 51 de conveniencia (11,1 %) y 5 de nicho (2,4 %). La silueta de 0,346 indica una estructura débil, pero la partición es estable (ARI 0,992 entre 10 semillas).
14. **Árbol de decisión (1:15).** Solo cae el 6,5 % de los casos, así que la exactitud engaña. El nivel Alto detectó 54 de las 64 caídas de la prueba (recall 0,84, precisión 0,42) y las alertas de su umbral acertaron el 80 %, con ROC-AUC de 0,935. Listado vigente: 7 tiendas en nivel Alto (3 con alerta) y ninguna en Medio.

### Bloque 2 · Miguel Angel Cortez Aldana

15. **Power BI (1:30).** Cinco páginas en modo Importar por ODBC cifrado. El modelo tiene solo las 19 tablas de `gold`, 24 relaciones y 78 medidas DAX. Cada página indica su decisión, decisor y frecuencia. Si hay tiempo, mostrar en vivo la página 4 o la 5.
16. **Recomendaciones (1:15).** Cada decisión tiene respuesta, impacto, puesta en marcha y monitoreo (informe, sección 9). Las capas se cargan cada mes y los modelos se reentrenan en la frecuencia de su decisión.

### Bloque 1 · Jesus Anthony Bruno Stroebel

17. **Conclusiones (0:45).** Qué permite decidir hoy el sistema, sus límites (un condado, un año de prueba, un puntaje de riesgo que no es una probabilidad calibrada) y qué falta para producción (tareas programadas y datos de inventario).
18. **Preguntas (0:15).** Tener abiertos SSMS, el notebook 02 y Power BI.

---

## 2. Demostraciones en vivo

**Antes de la defensa:** el servicio `SQL Server (SQLEXPRESS)` está iniciado, `DW_AMBAR` existe, está instalado el ODBC Driver 17 y el entorno `.venv` tiene `mineria/requirements.txt`. Todos los comandos se ejecutan en PowerShell desde la raíz del repositorio.

| Pedido del docente | Qué ejecutar | Duración medida | Qué mostrar |
|---|---|---|---|
| Carga completa de las tres capas | `sqlcmd -S .\SQLEXPRESS -E -d DW_AMBAR -Q "EXEC control.usp_carga_completa"` | 134-137 s | El mensaje final y la consulta de verificación |
| Reconstrucción en base vacía | `$env:RUTA_DATOS = "$PWD\data\raw"` y luego `sqlcmd -S .\SQLEXPRESS -E -b -f 65001 -i sql\ejecutar_todo.sql` | 2,5-3 min (146 s y 173 s en las dos pruebas de copia limpia del 2026-12-06) | Si `DW_AMBAR` no existe, la crea con todos sus objetos y la carga. Si existe, no la borra: vuelve a cargar sin duplicar. En una base nueva, los resultados de minería aparecen después de ejecutar los notebooks 01 a 04 en orden |
| Una consulta | `sqlcmd -S .\SQLEXPRESS -E -d DW_AMBAR -i sql\04_consultas\02_pareto_productos_abc.sql` | menos de 1 s | Clase ABC con `SUM() OVER (... ROWS UNBOUNDED PRECEDING)` |
| Un notebook | `cd mineria` y luego `..\.venv\Scripts\python -m nbconvert --to notebook --execute --inplace 02_arima_y_comparacion.ipynb` | 173-185 s en tres ejecuciones del 2026-12-06; 318 s y 322 s en otras dos | Las tablas de comparación y que `gold.fact_pronostico` se actualizó |
| Actualizar los informes | Abrir `powerbi\INF432_PF_Bruno_Cortez_Villarroel_Informes.pbix` → **Actualizar** | 5-11 s (dos actualizaciones del 2026-12-06: 10,8 s y 5,2 s) | Las tarjetas de la página 1 coinciden con SQL: USD 146,7 M (la tarjeta redondea a $147 mill.), 111 tiendas, margen 33,8 % |

Consulta de verificación tras la carga (no muestra las columnas de usuario ni de equipo):

```powershell
sqlcmd -S .\SQLEXPRESS -E -d DW_AMBAR -W -Q "SELECT lote_id, estado, mensaje FROM control.lote_carga; SELECT tramo, entidad, resultado FROM control.vw_cifras_control WHERE lote_id = (SELECT MAX(lote_id) FROM control.lote_carga);"
```

Si Power BI pide credenciales al actualizar, se elige **Windows → usar las credenciales actuales**. Nunca se acepta la opción de conectarse **sin cifrado**.

---

## 3. Preguntas y respuestas (56)

Cada respuesta dice dónde mostrar la evidencia. Las preguntas marcadas con ★ son las más difíciles.

### A. Problema, decisiones y datos

1. **¿Por qué estas fuentes y no un dataset de las lecciones?** Son datos públicos, reales y con licencia (Iowa Department of Revenue, CC BY 4.0; Census Bureau, dominio público), al nivel de línea de factura y con seis años de historia. El DW se diseñó desde cero. Se tomó el condado de Johnson para que el volumen fuera manejable: 698 515 líneas y 308 semanas, por encima del mínimo de 5 000 filas y 36 períodos. *Mostrar: README, sección Fuentes.*
2. **¿Quién decide D1, cada cuánto y con qué KPI?** El jefe de logística y almacén, cada semana: un plan a 13 semanas que se revisa los lunes. KPI: WAPE = Σ|real − pronóstico| / Σ real × 100. *Informe §2.1.*
3. **¿Qué es la matriz de bus y para qué sirve?** Cruza los procesos (hechos) con las dimensiones conformadas. Muestra qué dimensiones comparte cada hecho (`dim_fecha` y `dim_tienda` son comunes) y qué decisión atiende cada uno, y es lo que permite cruzar ventas, segmentos y riesgo en Power BI. *Informe §2.2.*
4. **¿Hay datos personales?** No. Las tiendas son comercios con licencia pública: nombre comercial y dirección del local, sin nombres de personas, documentos, teléfonos ni correos. Se verificó con un barrido de columnas de Bronce, Plata y Oro. `control.lote_carga` registra el usuario y el equipo que ejecutan cada carga: es metadato operativo, no se publica en Power BI ni aparece en las evidencias. *Auditoría DA5 y RE5.*
5. **¿La organización existe?** Es un escenario: una oficina regional que tomaría estas decisiones. Los datos y las cifras son reales y se dice así en la portada y en el informe.

### B. SQL Server y arquitectura medallón

6. **¿Por qué tres capas y no cargar directo al modelo?** Por trazabilidad y para poder reprocesar. Bronce es la copia fiel del archivo con lote, archivo y fecha de extracción. Plata es la versión tipada, estandarizada y sin duplicados, con las reglas aplicadas. Oro es la estrella para el análisis. Cualquier cifra de Oro se puede seguir hasta la línea de origen.
7. **★ ¿Por qué Bronce guarda todo como NVARCHAR?** Para que ninguna fila se pierda por un error de conversión al cargar. Los tipos se validan en Plata con `TRY_CONVERT` y reglas, y la fila que no pasa queda registrada en `control.rechazo` con su contenido original en JSON.
8. **★ ¿Cómo saben que el archivo cargado es el correcto?** El manifiesto (`data/raw/manifiesto_fuentes.csv`) guarda filas, bytes y SHA-256. Bronce calcula `HASHBYTES('SHA2_256', BulkColumn)` sobre `OPENROWSET(BULK …, SINGLE_BLOB)` y lo compara. También compara las filas y el importe cargados con el manifiesto. Si algo no coincide, `THROW` y la capa se revierte: error 50010 si cambia el hash, 50012 si cambian las filas y 50013 si cambia el importe. Por eso el repositorio trae `.gitattributes` con `data/raw/** -text`: las fuentes tienen finales LF y Git para Windows, con su configuración por defecto (`core.autocrlf=true`), los pasaría a CRLF al clonar, y el hash ya no coincidiría. Para actualizar las fuentes, `data/descargar_fuentes.py --actualizar` arma el corte nuevo en una carpeta aparte y lo publica completo, con su manifiesto; si algo falla, `data/raw` sigue con el corte anterior. *`sql/01_bronze/02_usp_bronze.sql` y `docs/evidencias/prueba_copia_limpia.txt`.*
9. **★ ¿Qué pasa si dos personas lanzan la carga a la vez?** `control.usp_carga_completa` toma `sp_getapplock` en modo exclusivo sobre `DW_AMBAR.carga_completa`, con `@LockTimeout = 0`, así que la segunda ejecución falla de inmediato con el error 50090. Un lote que quedó `EN_CURSO` por una interrupción se marca `FALLIDO` al iniciar el siguiente.
10. **★ ¿Qué pasa si las cifras no cuadran?** Cada procedimiento de capa trabaja en una transacción (`XACT_ABORT ON`, `TRY/CATCH`) y valida sus cifras antes del `COMMIT`. Si no cuadran, lanza `THROW`: esa capa se revierte, el lote queda `FALLIDO` con el mensaje y las capas siguientes no se ejecutan. Al final, el orquestador comprueba otra vez que todas las cifras cuadren (50091), que estén los tres tramos (50092) y que el importe cuadre de extremo a extremo (50093).
11. **¿Cómo demuestran que la carga se puede repetir?** Bronce y Plata se vacían y se recargan en cada lote. Oro usa `MERGE` por clave natural: inserta, actualiza o borra solo lo que cambió. Hubo dos cargas completas seguidas: lote 1 en 137 s y lote 2 en 134 s, cada uno con 24 de 24 cifras que cuadran, y el lote 2 insertó 0 filas en `fact_ventas`. *`docs/evidencias/ejecucion_1_base_vacia.txt` y `ejecucion_2_repeticion.txt`.*
12. **¿Qué índices hay en Oro y por qué?** `fact_ventas` tiene un índice columnstore agrupado (`CCI_fact_ventas`): comprime y lee en modo por lotes, ideal para las agregaciones OLAP sobre 700 000 filas. Hay 17 índices además de las claves primarias, y 24 claves foráneas de los hechos a las dimensiones.
13. **¿Cómo trataron los duplicados?** Con la regla V-DUP-01: la fuente publica dos veces 126 días completos, 70 947 líneas idénticas (USD 15,06 M, un 10,3 % de la venta). Se excluyen en Plata y quedan en `control.rechazo`. La regla P-DUP-01 excluye 2 390 productos repetidos del catálogo.
14. **¿Qué otras reglas de calidad aplicaron?** Hay 28 en Plata (V 18, P 3, T 4, C 3) y una en Oro. Ejemplos:
    - **V-COR-04**: los litros de 2025-2026 vienen redondeados a entero (31 289 líneas). Se recalculan como botellas × volumen / 1000 y el valor publicado se guarda en `litros_fuente`.
    - **V-COR-05**: los números de tienda y proveedor con ceros a la izquierda se pasan a entero (160 932 líneas).
    - **V-COR-03**: las 933 líneas sin dirección se imputan con la línea más cercana de la misma tienda.
15. **¿Por qué el rechazo se guarda en JSON?** Conserva la fila original completa sin necesitar una tabla de rechazos por fuente. Se valida con `ISJSON` y permite auditar o reprocesar.

### C. Modelo estrella

16. **¿Cuál es el grano de `fact_ventas`?** Una fila por línea de factura (`linea_id`), es decir, producto × tienda × día, el nivel más fino que publica la fuente. Medidas: botellas, litros, venta, costo y margen. El costo solo existe desde el 01-07-2025.
17. **★ ¿Por qué SCD2 en producto, tienda y proveedor y SCD1 en el resto?** Sus atributos cambian (nombre, categoría, precio, dirección, estado de la licencia) y la venta debe apuntar a la versión vigente en su fecha. Las columnas son `valido_desde`, `valido_hasta`, `es_actual` y `version`. Las demás dimensiones no necesitan historia y se sobrescriben (SCD1). Si la fuente corrige la historia, la carga de Oro recalcula las vigencias, reasigna las ventas, la instantánea mensual y los resultados de minería a las versiones nuevas y recién entonces borra las obsoletas. `sql/05_pruebas/01_prueba_oro_correcciones.sql` lo prueba dentro de una transacción que se deshace.
18. **¿Para qué sirve el miembro desconocido −1?** Para no perder hechos cuando falta la clave de una dimensión, sin romper la integridad referencial. El procedimiento de Oro cuenta cuántas líneas apuntan a −1 en cada dimensión y lo registra como paso del lote.
19. **¿Por qué claves sustitutas?** Las claves de origen cambian de formato (los ceros a la izquierda) y una clave de negocio con SCD2 tiene varias versiones. La clave sustituta entera las independiza, hace los joins más baratos y permite el −1.
20. **¿Cómo se genera `dim_fecha`?** Con `gold.usp_generar_dim_fecha`: 2 922 días del 2020-01-01 al 2027-12-31, con semana ISO, mes, trimestre y feriados de Iowa. La clave tiene la forma `aaaammdd`.
21. **¿Estrella o copo de nieve?** Estrella: cada dimensión se une directamente al hecho. Categoría y familia son atributos de `dim_categoria`. Hay 7 hechos: ventas, ventas tienda-mes, población por condado y los 4 de minería.
22. **¿Por qué los resultados de minería están en Oro?** Lo exige el enunciado, y así Power BI lee una sola capa. `dim_modelo` documenta los parámetros, la ventana de entrenamiento y cuál es el modelo elegido de cada decisión.

### D. Consultas OLAP y de ventana

23. **¿Qué diferencia hay entre ROLLUP, CUBE y GROUPING SETS?** ROLLUP da subtotales jerárquicos (año → familia → total), CUBE todas las combinaciones (canal × año) y GROUPING SETS una lista explícita. `GROUPING()` distingue las filas de subtotal. Consulta 01: ROLLUP; consulta 04: CUBE.
24. **¿Cómo calculan el Pareto (ABC)?** Con `SUM(venta) OVER (ORDER BY venta DESC, producto_id ROWS UNBOUNDED PRECEDING)` dividido por el total. La clase A llega al 80 %: 637 productos (16,4 %). *Consulta 02.*
25. **¿Para qué sirve LAG(52)?** Compara cada semana con la misma del año anterior. Las medias móviles usan `AVG() OVER (ORDER BY semana ROWS BETWEEN 3 PRECEDING AND CURRENT ROW)` (4 semanas) y una centrada de 13. *Consulta 03.*
26. **★ ¿Por qué ROWS y no RANGE?** Con ORDER BY, RANGE incluye los empates como un mismo bloque y SQL Server lo resuelve con una tabla de trabajo en disco. ROWS cuenta filas físicas: es determinista y más rápido. En el Pareto, el desempate por `producto_id` hace el orden total.

### E. Prophet

27. **★ ¿Cómo funciona Prophet?** Es un modelo aditivo y(t) = g(t) + s(t) + h(t) + ε (Taylor y Letham, 2018):
    - g(t) es una tendencia lineal por tramos con puntos de cambio.
    - s(t) es la estacionalidad como serie de Fourier.
    - h(t) son los feriados.

    Los parámetros se estiman por máximo a posteriori con Stan. El intervalo se obtiene simulando cambios futuros de tendencia, con la frecuencia y la magnitud de los históricos, más el ruido. Fuentes: Taylor y Letham (2018), la documentación oficial de Prophet (Meta, s. f.) y Hyndman y Athanasopoulos (2021). *Informe §7.1.*
28. **¿Qué controla `changepoint_prior_scale` y por qué 0,2?** Es la escala de la distribución previa de Laplace sobre los cambios de pendiente: más alta, tendencia más flexible. Se eligió por validación cruzada entre 48 combinaciones. También se fijaron `seasonality_prior_scale` = 1, modo aditivo, orden anual 10 y sin feriados.
29. **¿Cómo evitaron evaluar con datos de entrenamiento?** Con una división temporal: 256 semanas de entrenamiento (hasta 2025-11-24) y 52 de prueba (2025-12-01 a 2026-11-23) que no se usaron para ajustar nada. Los parámetros se eligieron con validación cruzada de origen móvil dentro del entrenamiento: 156 semanas iniciales y un corte cada 13 con horizonte de 13, lo que da 7 cortes.
30. **¿Por qué sin feriados si Prophet los admite?** Se probó: con feriados el WAPE de validación sube a 16,31 %. En datos semanales, un feriado de un día se diluye, y Navidad y Año Nuevo ya quedan en la estacionalidad anual.
31. **¿Qué dicen los componentes?** La estacionalidad anual tiene su pico a fines de agosto (semana ISO 35, +7 125 L) y su valle a inicios de enero (ISO 2, −6 264 L), con una tendencia que baja de forma suave. La decisión: reforzar agosto y octubre y reducir la primera quincena de enero.
32. **¿Qué es la cobertura del intervalo?** Es la proporción de semanas de prueba cuyo valor real cae dentro del intervalo del 95 %. Prophet cubre el 98,1 % (intervalo algo ancho) y ARIMA el 96,2 % (el más cercano al 95 % nominal). Por eso el stock de seguridad usa el intervalo de ARIMA.
33. **¿Por qué WAPE y no solo MAPE?** El MAPE pesa igual todas las semanas y se dispara en las de poco volumen. El WAPE pondera por litros, igual que el costo logístico. El RMSE castiga los errores grandes, y por eso se informan los tres, además del MAE.

### F. ARIMA y comparación

34. **★ ¿Por qué no un SARIMA con m = 52?** El año tiene 52,18 semanas: el período no es entero y se desfasa con los años de 53 semanas. Un SARIMA con m = 52 estima polinomios de grado 52 o más con solo 256 semanas, lo que es inestable y lento. La alternativa estándar es la regresión armónica dinámica: errores ARIMA más pares de Fourier y regresores de feriados (Hyndman y Athanasopoulos, 2021).
35. **¿Cómo eligieron d?** Sobre el logaritmo de los litros, ADF da p < 0,0001 (rechaza la raíz unitaria) y KPSS da p ≥ 0,10 (no rechaza la estacionariedad), así que d = 0. Con d = 0 la constante es obligatoria (`with_intercept=True`). Si no, la búsqueda paso a paso compensa la falta de media con una raíz AR unitaria.
36. **★ ¿Cómo eligieron p, q y K?** Para cada K de 1 a 10, `auto_arima` paso a paso (p y q hasta 5) minimiza el AICc con d fijo. K = 7 da el menor AICc (−61,08), con ARIMA(3,0,0) con constante, 14 términos de Fourier y 2 regresores de feriados. Se verificó que todas las raíces AR y MA tengan módulo mayor que 1, y el ACF/PACF del resto (sin Fourier ni feriados) se usó para identificar p y q.
37. **¿Qué dice el diagnóstico de residuos?** Ljung-Box da p = 0,059 a 13 rezagos y p = 0,065 a 26: no hay autocorrelación en el horizonte operativo. A 52 rezagos da p = 0,0001: queda la autocorrelación del año anterior, que se declara como limitación. Jarque-Bera da p = 0,084: no se rechaza la normalidad, así que los intervalos son razonables.
38. **★ Si el elegido es el ingenuo, ¿para qué sirve Prophet?** La regla, fijada antes de ver la prueba, elige el menor WAPE en las 52 semanas: ingenuo 13,98 %, Prophet 15,26 % y ARIMA 15,61 %. Diebold-Mariano da p ≥ 0,77, así que las diferencias no son significativas. Prophet sigue aportando:
    - Explica la estacionalidad.
    - Tiene el menor RMSE (4 428 L frente a 4 913 del ingenuo), es decir, menos errores grandes.
    - En la validación cruzada superó al ingenuo (WAPE 15,83 % frente a 18,17 %).

    El orden entre modelos no es estable, y por eso la elección se revisa cada trimestre.
39. **¿Qué es la prueba de Diebold-Mariano?** Contrasta si dos pronósticos tienen la misma pérdida esperada a partir de la diferencia de sus pérdidas. La varianza incluye autocovarianzas hasta h − 1 (h = 13) porque los errores a varios pasos están autocorrelacionados, y se aplica la corrección de Harvey para muestras pequeñas. Aquí da p ≥ 0,77 en los tres pares. Eso no demuestra que los modelos sean equivalentes: con 52 semanas de prueba, la prueba tiene poca potencia. Por eso decide la regla fijada de antemano.
40. **¿Qué es el ingenuo estacional?** Pronostica cada semana con el valor de la misma semana del año anterior: ŷₜ = yₜ₋₅₂. Es la referencia mínima: un modelo que no la supera no agrega valor.

### G. k-means y árbol de decisión

41. **¿Por qué logaritmo y estandarización antes de k-means?** k-means usa distancia euclidiana, y sin escalar dominaría la variable de mayor magnitud. Las variables con colas largas (venta, pedidos) van con `log1p` y luego todas con puntaje z. Las variables son recencia, pedidos, venta, precio por litro y productos distintos, todas de los últimos 12 meses.
42. **★ ¿Por qué k = 3 si la silueta es baja (0,346)?** La regla, fijada de antemano, es la mayor silueta entre 3 y 6 grupos, el rango que se puede convertir en niveles de servicio. Calinski-Harabasz también tiene su máximo en k = 3 (46,3). Con k = 7 u 8 la silueta sube solo porque aíslan tiendas atípicas. Una silueta de 0,35 indica estructura débil (Kaufman y Rousseeuw, 1990). La partición se justifica por su estabilidad (ARI 0,992 frente a 10 semillas) y su utilidad para D2. Las tiendas más lejanas a su centroide se revisan a mano, y esa distancia está guardada en Oro. Las cifras de cada descripción se calculan del perfil, y si otra ejecución cambia la partición, el notebook se detiene antes de publicar hasta que se revisen los nombres y los niveles de servicio.
43. **¿Qué es el índice de Rand ajustado?** Mide el acuerdo entre dos particiones, corregido por el azar: 1 es idéntico y 0 es lo que daría el azar. Se comparó la partición elegida con las de otras 10 semillas.
44. **★ ¿Cómo evitaron la fuga de información en el árbol?** `gold.vw_mineria_tiendas_riesgo` calcula las 14 variables de cada tienda en el mes de corte M usando solo meses ≤ M. El objetivo mira los 3 meses siguientes. La división es temporal: la prueba son los cortes de 2025-09 a 2026-08, con 988 casos de 85 tiendas. Entre el último corte de entrenamiento (2025-05) y la prueba quedan 3 meses sin usar. La búsqueda de hiperparámetros y del umbral usa 4 pliegues de meses completos, sin barajar y con 3 meses de separación: ninguna etiqueta de entrenamiento mira meses de su validación, y un `assert` lo comprueba. Antes usaba `TimeSeriesSplit(4)` sobre las filas, que podía partir un mes y dejar etiquetas de entrenamiento solapadas con la validación. Se corrigió tras la revisión externa y el árbol se volvió a entrenar.
45. **¿Por qué no usar la exactitud?** Solo cae el 6,5 % de los casos: decir siempre «no cae» acierta el 93,5 %, y el árbol acierta el 96,7 %. Se usan recall, precisión y PR-AUC (0,694, unas 11 veces la tasa base), más ROC-AUC (0,935).
46. **¿Cómo se fijaron los niveles de riesgo?** Están en `gold.dim_nivel_riesgo` desde antes de entrenar: Bajo < 0,35 ≤ Medio < 0,65 ≤ Alto.
    - En la prueba, el nivel Alto dio 129 alertas, con precisión 0,419, recall 0,844 y F1 0,560.
    - La regla simple (trimestre por debajo del 60 % de hace un año) da precisión 0,608, recall 0,703 y F1 0,652.
    - El nivel Alto detecta 9 caídas más (54 frente a 45) a cambio de 55 alertas más. Dentro de él, las 51 alertas del umbral de máximo F1 (puntaje ≥ 0,935) tienen precisión 0,804 y F1 0,713, mejor que la regla: son las primeras visitas.
47. **¿Qué hacen `class_weight="balanced"` y la profundidad?** `balanced` repondera las clases en proporción inversa a su frecuencia, para que las caídas influyan en los cortes. El criterio (Gini o entropía), la profundidad (2 a 6) y el mínimo de casos por hoja (10 a 80) se eligieron con `GridSearchCV` según el PR-AUC de esos 4 pliegues (0,567 ± 0,083): CART con entropía, profundidad 4 y hojas de al menos 10 casos, 14 hojas en total. El PR-AUC es 0,658 en entrenamiento y 0,694 en prueba, así que no hay señales de sobreajuste.

### H. Power BI y DAX

48. **¿Cómo garantizan que Power BI solo lee Oro?** Las 19 tablas navegan a `Name="gold",Kind="Schema"` por ODBC Driver 17 con `encrypt=yes`. No hay consultas nativas a Bronce, Plata ni control. Las 24 relaciones reproducen la estrella. *Auditoría PB2.*
49. **¿Por qué modo Importar y no DirectQuery?** El volumen es chico y la carga es mensual: Importar da visuales rápidos e inteligencia de tiempo completa sin consultar SQL Server Express en cada clic. A cambio, los datos son los de la última actualización.
50. **Explique `Venta 12 meses` y `Crecimiento interanual 12M %`.**
    - `Fecha del último dato` convierte la mayor `fecha_key` (aaaammdd) de `fact_ventas` en una fecha.
    - `Venta 12 meses` usa la ventana `EDATE(fin, −12) + 1` … `fin` con `CALCULATE([Venta USD], REMOVEFILTERS(dim_fecha), DATESBETWEEN(...))`.
    - El crecimiento es `DIVIDE(12M − 12M anteriores, 12M anteriores)`. `DIVIDE` evita la división por cero.
51. **★ ¿Qué es la transición de contexto?** Dentro de un iterador, una referencia a una medida convierte el contexto de fila en contexto de filtro, como si estuviera envuelta en CALCULATE. En `Productos para el 80 %`, `ADDCOLUMNS(VALUES(dim_producto[producto_id]), "@v", [Venta 12 meses])` calcula la venta de cada producto gracias a esa transición.
52. **★ ¿Por qué la medida de Pareto usa búsqueda binaria con TOPN?** DAX no tiene bucles. Para hallar el menor N cuyos N mejores productos suman el 80 %, la medida despliega una búsqueda binaria sobre N con `TOPN` y `SUMX`, en unos log₂(n) pasos, en vez de un acumulado con `RANKX` por producto, que crece en forma cuadrática. Cada `TOPN` desempata por `dim_producto[producto_id]`, como el `ORDER BY venta DESC, producto_id` de la consulta: sin ese desempate, `TOPN` devuelve todas las filas empatadas en el límite y la búsqueda se podía quedar corta (con ventas 50, 25 y 25 contaba 2 productos en vez de 3). Se corrigió tras la revisión externa. Da 637, igual que la consulta SQL.
53. **¿Cómo sabe Power BI cuál es el modelo elegido?** Por la columna `dim_modelo[es_elegido]` que escribe el notebook 02. `WAPE prueba (modelo elegido)` = `CALCULATE([WAPE prueba], REMOVEFILTERS(dim_modelo), dim_modelo[decision] = "D1", dim_modelo[es_elegido] = TRUE())`.

### I. Reproducibilidad, seguridad y límites

54. **¿Cómo se conectan sin exponer credenciales?** Con variables de entorno `AMBAR_SQL_*` en `.env`, que está en `.gitignore`. Por defecto usan autenticación integrada de Windows, sin contraseña, y `Encrypt=yes`. `TrustServerCertificate=yes` solo se usa con el certificado autofirmado del servidor local; con un servidor remoto se pone `AMBAR_SQL_TRUST_CERT=no`. El `.pbix` no guarda credenciales.
55. **¿Cómo garantizan que los notebooks son reproducibles?** Usan semilla fija 42, rutas relativas y leen Oro con `ambar.leer_oro`, que rechaza las consultas que nombran bronze, silver o control, también entre corchetes o comillas. Es una ayuda contra errores, no un permiso: el aislamiento real exigiría una identidad de SQL Server con permisos solo sobre el esquema `gold`. El notebook 02 comprueba, fecha por fecha, que las 52 semanas de Prophet sean las de su prueba. La escritura es idempotente: borra e inserta por modelo. Se ejecutan de principio a fin con nbconvert y sus registros están en `docs/evidencias/`. El 2026-12-06 se volvió a ejecutar el notebook 02 y Oro quedó idéntico (706 filas de pronóstico y 97 métricas).
56. **¿Qué limitaciones reconocen?**
    - Un solo condado.
    - Un solo año de prueba, en el que los pronósticos no difieren de forma significativa.
    - El puntaje de riesgo ordena bien pero no es una probabilidad calibrada.
    - El margen solo existe desde julio de 2025.
    - No hay datos de inventario para optimizar el stock.

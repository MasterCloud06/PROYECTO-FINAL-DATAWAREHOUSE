# ÁMBAR · Matriz de auditoría de cumplimiento

Proyecto final INF432 · Grupo Bruno-Cortez-Villarroel · revisión del 2026-12-06

Esta matriz contrasta cada exigencia del enunciado con lo que contiene el repositorio. Los estados son tres:

- **CUMPLIDO**: se comprobó con una consulta en vivo a `DW_AMBAR`, ejecutando el script o el notebook, o abriendo el archivo entregado.
- **PENDIENTE**: depende de una acción del grupo que esta revisión no puede hacer, como subir el repositorio, hacer los commits o ensayar la defensa.
- **NO CUMPLIDO**: el requisito falta.

Los códigos de la columna «Evidencia» (BD1, ET2, MI1…) remiten a [`evidencias/auditoria_verificaciones.txt`](evidencias/auditoria_verificaciones.txt). Ese archivo registra 56 comprobaciones automáticas, todas correctas, sobre la base, las consultas, los notebooks, Power BI, las correcciones de la revisión externa, los documentos y el repositorio. Las seis de la revisión (PR1 a PR6) ejecutan las pruebas automáticas o revisan el código y la base corregidos. Las páginas citadas son las del informe en PDF.

**Resultado: 62 filas CUMPLIDO, 8 PENDIENTE y 0 NO CUMPLIDO.** Ningún pendiente es técnico. Varias filas repiten el mismo pendiente, que se reduce a tres tareas del grupo (sección 7):

1. Subir el repositorio `INF432_PF_Bruno_Cortez_Villarroel` con commits de todos.
2. Crear la etiqueta `entrega-final`.
3. Preparar la defensa.

## 1. Requisitos técnicos mínimos (§5 del enunciado)

| N.º | Requisito | Estado | Evidencia |
|---|---|---|---|
| R1 | Matriz de decisiones: al menos 3 decisiones con decisor, frecuencia, KPI con fórmula, pregunta analítica, datos de Oro y técnica. Cada algoritmo y cada página apunta a una fila | CUMPLIDO | **Matriz:** 4 decisiones (D1 a D4) en la Tabla 1 del informe (§2.1, p. 4), cada KPI con su fórmula. **Modelos:** `gold.dim_modelo.decision` liga Prophet, ARIMA e ingenuo a D1, k-means a D2 y el árbol a D4 (MI3). **Consultas:** las 6 apuntan a D1–D4 (Tabla 1). **Power BI:** cada página indica su decisión (PB1). |
| R2 | Base del grupo con un esquema por capa y otro de control. Cada fuente entra sin cambios a Bronce con un procedimiento almacenado | CUMPLIDO | BD1: esquemas `bronze`, `silver`, `gold` y `control`. BD2: 4 procedimientos de Bronce, uno por fuente. Bronce carga texto sin transformar y antes verifica el SHA-256 de cada archivo contra `data/raw/manifiesto_fuentes.csv` (§4.1, p. 7). |
| R3 | Procedimiento de Bronce a Plata con tipos, estandarización, duplicados eliminados con regla documentada, filas inválidas registradas y cifras de control | CUMPLIDO | BD2: `silver.usp_cargar_plata`. ET5: 28 reglas en Plata y 1 en Oro. ET4: V-DUP-01 descarta 70 947 duplicados exactos de ventas y P-DUP-01 2 390 de productos; cada fila guarda su registro original en JSON. ET2: cifras de control. |
| R4 | Oro con matriz de bus, grano, al menos 1 hecho y 4 dimensiones, dimensión de fechas generada, claves sustitutas, miembro desconocido, claves foráneas, índices y diccionario. Carga re-ejecutable con SCD1 (SCD2 se valora) y cifras de control. Bitácora ETL | CUMPLIDO | **Bus y grano:** §2.2 (p. 5) y §4.3 (p. 8). **Modelo:** BD3 (7 hechos, 12 dimensiones); BD7 (`gold.usp_generar_dim_fecha`); BD4 (clave sustituta y fila −1 en las 12); BD5 (24 FK y 17 índices); BD8 (diccionario de 204 filas). **Carga:** BD6 (SCD2 en producto, tienda y proveedor); ET3 (la segunda carga inserta 0 hechos); ET2. **Bitácora:** DO3. |
| R5 | Al menos 5 consultas sobre Oro con subtotales y funciones de ventana. Vistas para minería | CUMPLIDO | CO y CO0: 6 consultas ejecutadas sin errores, 5 con ROLLUP o CUBE y las 6 con OVER. BD3: 4 vistas. |
| R6 | Prophet y ARIMA sobre la misma serie y comparados, más dos algoritmos, en Python, leyendo solo Oro y guardando en Oro | CUMPLIDO | MI1–MI3. NB0: los cuatro notebooks leen Oro con `ambar.leer_oro`, que rechaza las consultas que nombran bronze, silver o control, también entre corchetes o comillas. Es una convención del código, no un permiso de la base (sección 9). El notebook 02 exige que las 52 semanas de prueba de Prophet sean, fecha por fecha, las de ARIMA. Una consulta en vivo confirmó que Prophet, ARIMA e ingenuo comparten las mismas 52 semanas de prueba (2025-12-01 a 2026-11-23) y las mismas 13 de pronóstico (2026-11-30 a 2027-02-22). |
| R7 | Power BI conectado solo a Oro, modelo igual al esquema estrella, medidas DAX propias y al menos 5 páginas con su decisión | CUMPLIDO | PB1–PB4: 5 páginas; 19 tablas, todas del esquema `gold`; 78 medidas; 24 relaciones, las mismas 24 claves foráneas del DW. |
| R8 | Para cada decisión: respuesta, recomendación, impacto esperado, puesta en marcha y monitoreo (carga de las capas, reentrenamiento e indicador) | CUMPLIDO | Tabla 22 del informe (§9, p. 24) cubre las cuatro decisiones en las cuatro columnas. El DW se carga cada mes. Los notebooks 01 y 02 se re-ejecutan tras cada carga, el 03 cada trimestre y el 04 cada mes, con reentrenamiento trimestral. Cada decisión tiene su indicador y su umbral. |
| R9 | Las capas se reconstruyen en una base vacía con los scripts en orden. Los notebooks corren de principio a fin sin errores, con semilla fija y rutas relativas | CUMPLIDO | **Capas:** RE6 (`ejecucion_1_base_vacia.txt` y `ejecucion_2_repeticion.txt`, 0 errores y 24 cifras CUADRA en cada una) y ET1. **Notebooks:** NB (4 notebooks, 0 errores) y NB1 (registros de ejecución); semilla 42 (`ambar.SEMILLA`); ninguna ruta absoluta en `mineria/`. **Copia limpia:** probada dos veces, la segunda con los archivos corregidos tras la revisión externa. La copia del repositorio reconstruyó la base en otra base vacía, ejecutó los 4 notebooks y pasó las tres pruebas automáticas del README sin errores; las 19 tablas de Oro y las 24 cifras de control salieron idénticas a las de `DW_AMBAR` (RE8 y `prueba_copia_limpia.txt`). |

## 2. Requisitos de los datos (§4.1 del enunciado)

| Requisito | Estado | Evidencia |
|---|---|---|
| Al menos dos fuentes heterogéneas | CUMPLIDO | DA3: 9 archivos de 4 fuentes, en CSV y JSON Lines. Son las ventas, los productos y las tiendas de Iowa, y la población del U.S. Census Bureau. |
| Una dimensión conformada desde más de una fuente o con limpieza real | CUMPLIDO | DA4: `dim_producto` une el catálogo con las ventas (9 543 productos del catálogo y 6 que solo aparecen en ventas). Las reglas de ET5 corrigen problemas reales de la fuente. |
| Transacciones con fecha | CUMPLIDO | `gold.fact_ventas` guarda una fila por línea de factura, cada una con su fecha (DA1). |
| Serie con al menos 36 períodos | CUMPLIDO | DA2: 308 semanas (71 meses). |
| Hecho principal con al menos 5 000 filas | CUMPLIDO | DA1: 698 515 filas sin duplicados. |
| Origen citable, con licencia y en APA | CUMPLIDO | El README indica fuente, publicador y licencia (CC BY 4.0 o dominio público). DO2: 27 referencias APA en el Anexo C del informe, todas citadas en el texto. |
| Sin DW ya construido ni conjuntos usados en las lecciones | CUMPLIDO | Fuentes públicas de Iowa y del Census Bureau, descargadas con `data/descargar_fuentes.py`. El DW lo diseñó y lo carga el grupo. |
| Sin datos personales identificables | CUMPLIDO | DA5: ninguna columna de correo, teléfono ni documento en las tres capas. Las fuentes describen comercios con licencia, no personas. |

## 3. Rúbrica (100 puntos)

| Criterio | Pts | Estado | Evidencia del nivel «Excelente» |
|---|---:|---|---|
| 1. Problema de decisión y requerimientos | 10 | CUMPLIDO | Organización y problema en §1 (p. 3). Matriz de decisiones con decisor, frecuencia, KPI con fórmula y pregunta (Tabla 1, p. 4). Matriz de bus coherente con D1–D4 (§2.2, p. 5). |
| 2. Capas Bronce y Plata | 12 | CUMPLIDO | R2 y R3: cada capa con su procedimiento (BD2), reglas documentadas (ET5 y §5.2), rechazos registrados (ET4). Las cifras de control cuadran en todos los tramos de las dos cargas (ET2: 24 de 24). |
| 3. Capa Oro: modelo dimensional | 14 | CUMPLIDO | R4: grano declarado por hecho, estrella de 7 hechos y 12 dimensiones, `dim_fecha` generada, claves sustitutas y miembro −1. Además, 24 FK y 17 índices (uno de ellos columnar), carga re-ejecutable (ET3) y diccionario completo (BD8 y Anexo D). |
| 4. Consultas analíticas | 5 | CUMPLIDO | R5. Cada consulta responde una pregunta de la matriz (§6, p. 12). |
| 5a. Prophet | 12 | CUMPLIDO | **Explicación:** el §7.1 (p. 13) explica con palabras del grupo la tendencia por tramos con puntos de cambio, la estacionalidad de Fourier, los feriados, el ajuste y el intervalo. Cita a Taylor y Letham (2018), la documentación oficial (Meta, s. f.) y a Hyndman y Athanasopoulos (2021) (DO5). **Evaluación temporal:** entrenamiento hasta 2025-11-24, prueba de 52 semanas y validación cruzada con 7 cortes dentro del entrenamiento. **Componentes:** interpretados en `01_prophet.ipynb`. **Pronóstico en Oro:** las 321 filas de Prophet guardan su intervalo del 95 % (MI1). **Decisión:** §9. |
| 5b. ARIMA y comparación | 8 | CUMPLIDO | **Misma serie y misma prueba** que Prophet (R6). **Modelo justificado:** ADF y KPSS, ACF y PACF del resto tras quitar Fourier y feriados, y `auto_arima` por AICc. **Diagnóstico:** Ljung-Box, Jarque-Bera y raíces fuera del círculo unidad. **Comparación:** Prophet, ARIMA e ingenuo estacional con MAE, RMSE, MAPE y WAPE, más Diebold-Mariano. La elección sigue una regla fijada antes de ver la prueba (§7.2 y §7.3, pp. 16–17). |
| 5c. Otros dos algoritmos | 10 | CUMPLIDO | **k-means (D2):** k elegido con una regla fijada de antemano (mayor silueta entre 3 y 6), con silueta, Calinski-Harabasz y Davies-Bouldin, y estabilidad medida con ARI (§7.4, p. 18). Las cifras de cada descripción salen del perfil y el notebook no publica una partición distinta de la revisada. **Árbol de decisión (D4):** partición temporal sin fuga, con 3 meses sin usar entre entrenamiento y prueba. Los hiperparámetros y el umbral se eligen por PR-AUC con 4 pliegues de meses completos y 3 meses de separación, así que ninguna etiqueta de entrenamiento mira meses de su validación. Se evalúa con ROC-AUC, PR-AUC y recall y precisión por nivel, frente a una regla simple (§7.5, p. 19). Ambos leen vistas de Oro y guardan sus resultados en Oro (MI2). |
| 6. Informes en Power BI | 12 | CUMPLIDO | R7. Muestran los pronósticos (página 4), los segmentos (página 3) y el riesgo por tienda (página 5). Las medidas están en el Anexo E. |
| 7. Decisiones y despliegue | 5 | CUMPLIDO | R8. |
| 8. Repositorio, documento y reproducibilidad | 7 | PENDIENTE | **Hecho:** estructura (RE1), README (RE2), informe con la plantilla, figuras comentadas y referencias APA (DO1 y DO2), reconstrucción en base vacía (RE6), notebooks (NB) y copia limpia del repositorio con resultados idénticos (RE8). **Falta:** historial de commits de todos los integrantes y la etiqueta `entrega-final` (sección 7). |
| 9. Defensa oral (individual) | 5 | PENDIENTE | La [guía de defensa](02_Guia_Defensa.md) reparte los 20 minutos entre los tres integrantes según sus roles (6:45, 6:45 y 6:30) y responde 56 preguntas. También detalla las demostraciones en vivo con el tiempo medido de cada una, incluida la actualización de Power BI (5-11 s). Falta ensayar con cronómetro y que cada integrante domine su parte y el resto del proyecto. |

## 4. Descuentos, reglas e integridad académica (§8.1 y §9 del enunciado)

| Situación o condición | Estado | Evidencia o acción |
|---|---|---|
| Sin repositorio o sin acceso del docente en la fecha de entrega (criterio 8 = 0 y −10) | PENDIENTE | Crear el repositorio `INF432_PF_Bruno_Cortez_Villarroel` (el grupo no tiene número asignado; sección 7) y, si es privado, agregar al docente como colaborador. |
| Etiqueta `entrega-final` creada fuera de plazo (−10 por día) | PENDIENTE | Crearla antes de la fecha límite. |
| Integrante sin commits (su criterio 9 no pasa de «Suficiente») | PENDIENTE | Cada integrante sube cambios con su propia cuenta. |
| DW ya construido o conjunto de datos de las lecciones (criterios 2 y 3 sin calificar) | CUMPLIDO | No se aplica: ver la sección 2. |
| Sin Prophet (−30) | CUMPLIDO | No se aplica: MI1. |
| Sin ARIMA (−10) | CUMPLIDO | No se aplica: MI1. |
| Menos de dos algoritmos además de Prophet y ARIMA | CUMPLIDO | No se aplica: MI2 y MI3. |
| Sin las tres capas separadas | CUMPLIDO | No se aplica: BD1 y BD2. |
| Menos de 5 páginas, o informes conectados a Bronce, Plata o archivos | CUMPLIDO | No se aplica: PB1 y PB2. |
| Algún requisito R1 a R9 sin cumplir | CUMPLIDO | No se aplica: ver la sección 1. |
| Capas que no se reconstruyen o notebooks que no se ejecutan (criterio 8 = 0 y −5) | CUMPLIDO | No se aplica: RE6, NB y RE8. La copia limpia se probó con la configuración de Git que tendría el docente en Windows. |
| Declarar el uso de IA y fuentes en el informe | CUMPLIDO | El «Anexo B · Declaración de uso de inteligencia artificial y fuentes» (p. 26) declara la herramienta (Claude, de Anthropic, a través de Claude Code), para qué se usó, qué hizo y qué adaptó el grupo y de dónde sale el código. Dice que el grupo no modificó a mano el código ni los textos: si alguien lo hace antes de entregar, hay que agregarlo. |
| Citar los notebooks, scripts y artículos de los que se tomaron ideas | CUMPLIDO | DO2: 27 referencias APA en el Anexo C, todas citadas en el texto. Incluyen los artículos de cada método y las bibliotecas Prophet, statsmodels, pmdarima y scikit-learn. |
| Entender todo lo entregado: cualquier integrante explica cualquier línea, gráfico o conclusión | PENDIENTE | Estudiar la [guía de defensa](02_Guia_Defensa.md), que incluye preguntas sobre SQL, DAX, Prophet, ARIMA, k-means y el árbol. |

## 5. Entregables y formatos (§6 del enunciado)

| Entregable | Estado | Evidencia |
|---|---|---|
| Repositorio `INF432_PF_G##` en GitHub, con solo el enlace en el aula virtual | PENDIENTE | La carpeta `INF432_PF_Bruno_Cortez_Villarroel` está lista para subir. El grupo no tiene número asignado, así que el nombre lleva los apellidos en lugar de `G##`; conviene confirmarlo con el docente (sección 7). |
| Estructura de carpetas de §6.2 | CUMPLIDO | RE1. |
| README con integrantes, rubro, fuentes y cómo reconstruir todo | CUMPLIDO | RE2: integrantes con nombre completo y registro, docente, rubro, fuentes y reconstrucción. |
| Número de grupo, integrantes, docente y fecha en portadas, pies de página y nombres de archivo | CUMPLIDO | Portadas del informe y de la bitácora, diapositivas 1, 2 y 18, encabezados y pies de página, y las 5 páginas del `.pbix` y de su PDF muestran «Grupo Bruno-Cortez-Villarroel», los tres integrantes con su registro, el docente Oscar Abuawad y la fecha (7 de diciembre de 2026). RE7: ningún marcador en los documentos ni en los nombres de archivo. El grupo no tiene número asignado: la carpeta y los archivos usan los apellidos. |
| Anexos A y B del informe completados por el grupo | CUMPLIDO | Anexo A (p. 26): rol, partes del proyecto y aporte de cada integrante, en partes iguales (33,3 % cada uno), los mismos roles de la diapositiva 2 y de la guía de defensa. Los fijó el asistente a pedido del grupo. Anexo B (p. 26) completo. |
| Sin contraseñas, cadenas con credenciales ni datos personales | CUMPLIDO | RE4, RE5 y DA5. `.env` está excluido en `.gitignore`. |
| Ningún archivo de más de 100 MB, y las fuentes de más de 50 MB se enlazan en el README en vez de subirse | CUMPLIDO | RE3: el archivo más grande pesa 29,8 MB, así que no hace falta ningún enlace. |
| `mineria/requirements.txt` y 4 notebooks numerados en orden de ejecución | CUMPLIDO | RE1 y NB. |
| `sql/` con las carpetas 00 a 04 y `ejecutar_todo.sql` | CUMPLIDO | RE1 y RE6. |
| Informe en `.docx` y `.pdf`, con la plantilla, de 20 a 30 páginas sin anexos y con las secciones pedidas | CUMPLIDO | DO1: 25 páginas sin anexos, contando portada e índice. DO2: 19 de 19 secciones. |
| Bitácora ETL en `.pdf` con el contenido mínimo | CUMPLIDO | DO3. También se entrega el `.docx`. |
| Diapositivas en `.pptx` y `.pdf`, con la plantilla, de 14 a 18 láminas y sin texto de contenido menor a 14 puntos | CUMPLIDO | DO4: 18 láminas; el texto más pequeño mide 14 puntos. |
| Power BI en `.pbix` y `.pdf` con todas las páginas | CUMPLIDO | PB4. También se entrega el proyecto `.pbip` en texto, que permite revisar el modelo y las medidas sin abrir Power BI. |

## 6. Lista de verificación del Anexo B del enunciado

| N.º | Ítem | Estado | Evidencia |
|---|---|---|---|
| 1 | La matriz de decisiones tiene al menos tres decisiones, con decisor, frecuencia y KPI | CUMPLIDO | R1 |
| 2 | Al menos dos fuentes integradas, citadas en APA y sin datos personales | CUMPLIDO | DA3, DA5 y DO2 |
| 3 | Tres capas en esquemas separados, cada una con su procedimiento | CUMPLIDO | BD1 y BD2 |
| 4 | Bronce guarda las fuentes sin cambios; la limpieza está en Plata y las filas inválidas quedan registradas | CUMPLIDO | R2, R3 y ET4 |
| 5 | Oro con 5 a 10 hechos y 12 a 15 dimensiones, claves sustitutas y grano documentado | CUMPLIDO | BD3 (7 hechos y 12 dimensiones) y BD4. Ver la nota A.3 de `00_Analisis_Inicial.md`. |
| 6 | La carga completa corre dos veces seguidas sin duplicar y registra sus cifras | CUMPLIDO | ET1 y ET3 |
| 7 | Las cifras cuadran de Bronce a Plata y de Plata a Oro | CUMPLIDO | ET2 |
| 8 | Al menos 5 consultas con subtotales y funciones de ventana | CUMPLIDO | CO0 |
| 9 | Prophet y ARIMA sobre la misma serie y comparados; el informe explica Prophet con fuentes | CUMPLIDO | R6, criterio 5a y DO5 |
| 10 | Otros dos algoritmos del curso, con sus métricas | CUMPLIDO | MI2 y criterio 5c |
| 11 | Los resultados de la minería están en Oro y se ven en Power BI | CUMPLIDO | MI1, MI2 y PB1 |
| 12 | Power BI con al menos 5 páginas, conectado solo a Oro y con la decisión de cada página | CUMPLIDO | PB1 y PB2 |
| 13 | Cada decisión termina con recomendación, impacto esperado y plan de monitoreo | CUMPLIDO | R8 |
| 14 | Las capas se reconstruyen en una base vacía y los notebooks corren de principio a fin | CUMPLIDO | RE6 y NB |
| 15 | Repositorio con la estructura pedida, README, commits de todos y etiqueta `entrega-final` | PENDIENTE | La estructura y el README están listos (RE1 y RE2). Los commits y la etiqueta, en la sección 7. |

## 7. Pendientes del grupo antes de la entrega

1. **Datos del grupo (hecho).** Los nombres con su registro, el docente y la fecha están en todos los entregables, y RE7 no encuentra ningún marcador. El grupo no tiene número asignado, así que la carpeta, los nombres de archivo y los pies de página usan los apellidos: `INF432_PF_Bruno_Cortez_Villarroel` y «Grupo Bruno-Cortez-Villarroel». Si el docente asigna un número:
   - cambiar `GRUPO` y `GRUPO_TEXTO` en `_trabajo_generadores/doc_comun.py`;
   - renombrar la carpeta raíz y los archivos de `docs/` y `powerbi/`;
   - en `powerbi/`, actualizar la ruta del informe en el `.pbip`, la del modelo semántico en `.Report/definition.pbir` y el `displayName` de los dos `.platform`;
   - regenerar el informe, la bitácora, las diapositivas y las páginas de Power BI (`gen_pbip.py`), guardar el `.pbip` como `.pbix`, exportar de nuevo los PDF y volver a generar las capturas de `powerbi/capturas`.
2. **Anexos A y B del informe (hecho).** El Anexo A asigna los roles en el orden de la diapositiva 2 y reparte el aporte en partes iguales (33,3 % cada uno). El Anexo B afirma que nadie modificó a mano el código ni los textos: si alguien lo hace antes de entregar, hay que agregarlo.
3. **Crear el repositorio** `INF432_PF_Bruno_Cortez_Villarroel` (o con el número que asigne el docente) y subir solo el enlace al aula virtual. Si el repositorio es privado, agregar al docente como colaborador.
4. **Commits de todos.** Cada integrante sube con su propia cuenta la parte que presenta según la guía de defensa. Un integrante sin commits no puede pasar de «Suficiente» en la defensa.
5. **Etiqueta `entrega-final`.** Crearla sobre el último commit antes de la fecha límite y subirla con `git push origin entrega-final`. Los commits posteriores no cuentan.
6. **Probar el repositorio subido.** En local ya se probó una copia limpia con resultados idénticos (`evidencias/prueba_copia_limpia.txt`). Después de subirlo, clonarlo desde GitHub en otra carpeta y comprobar que `.gitattributes` y las 9 fuentes de `data/raw` llegaron completas. Basta con el paso 1 del README: Bronce verifica el SHA-256 de cada fuente.
7. **Confirmar con el docente** que la ficha del proyecto (Anexo A del enunciado) está aprobada y que acepta el nombre del repositorio con los apellidos, ya que el grupo no tiene número. Consultarle también la discrepancia del Anexo B: pide 5 a 10 hechos y 12 a 15 dimensiones, mientras R4 pide 1 hecho y 4 dimensiones. ÁMBAR cumple las dos lecturas.
8. **Ensayar la defensa con cronómetro.** «Actualizar» en Power BI ya está medido: 10,8 s la primera vez y 5,2 s la segunda, en esta PC y sin errores. En la PC de la defensa puede variar.
9. **No ejecutar `data/descargar_fuentes.py` antes de la defensa.** Las fuentes de `data/raw` ya están completas y Bronce las verifica por SHA-256. Las descargas originales (`data/raw/_descargas`) se borraron para aligerar la carpeta, así que cualquier ejecución vuelve a bajar todo del portal. Si este publicó meses nuevos o correcciones, el resultado sería un corte nuevo y cambiarían todas las cifras del informe. Para actualizar más adelante: `--actualizar`, que arma el corte aparte y solo lo publica completo.

## 8. Problemas detectados y corregidos en esta revisión

| Problema | Corrección | Comprobación |
|---|---|---|
| Portadas, encabezados, pies de Power BI, nombres de archivo y Anexo A con marcadores en lugar de los datos del grupo (número, integrantes, docente, fecha y porcentajes de aporte) | Datos del grupo en un solo lugar (`doc_comun.py`); carpeta y archivos renombrados; informe, bitácora y diapositivas regenerados; `.pbix`, PDF y capturas de Power BI guardados de nuevo después de actualizar los datos. Roles iguales en el Anexo A, la diapositiva 2 y la guía: la diapositiva 15 (Power BI) pasa al bloque 2 y los tiempos quedan en 6:45, 6:45 y 6:30 | RE7 sin marcadores (ahora también revisa los nombres de archivo); las 50 comprobaciones siguen OK; `evidencias/actualizacion_powerbi.txt` |
| Las fuentes de `data/raw` tienen finales LF. Git para Windows, con su configuración por defecto (`core.autocrlf=true`), las habría pasado a CRLF al clonar: el SHA-256 dejaría de coincidir con el manifiesto, Bronce rechazaría la carga y la base no se reconstruiría (criterio 8 = 0 y −5) | `.gitattributes` con `data/raw/** -text`: Git guarda y extrae las fuentes byte a byte. El README lo explica en «Requisitos» | RE8 y `evidencias/prueba_copia_limpia.txt`: con la regla, un clon con `autocrlf=true` conserva el SHA-256 de las 9 fuentes; sin ella, el archivo del censo sale con 3 196 CRLF y su SHA-256 cambia |
| La declaración de uso de IA (Anexo B) presentaba al asistente como un apoyo puntual y terminaba con un aviso entre corchetes | Reescrita con lo que hizo el asistente, lo que hizo y adaptó el grupo y las fuentes del código | Fila «Declarar el uso de IA y fuentes» de la sección 4 |
| La guía de defensa no tenía medido cuánto tarda «Actualizar» en Power BI | Medido dos veces: 10,8 s y 5,2 s, sin errores y sin guardar cambios en el `.pbix` | `evidencias/actualizacion_powerbi.txt` |
| El informe no explicaba cómo funciona Prophet (§5.2 del enunciado y criterio 5a), y solo 1 de sus 25 referencias se citaba en el texto | Apartado «Cómo funciona Prophet» en el §7.1. Cada referencia tiene ahora su cita en el texto. Se agregaron como fuentes la documentación oficial de Prophet y statsmodels | DO2 y DO5, dos comprobaciones nuevas de la auditoría |
| Los notebooks 01 y 04 fallaban al guardar en Oro: `fact_pronostico.tramo` y `fact_riesgo_tienda.conjunto` admitían 12 caracteres y «ENTRENAMIENTO» tiene 13 | Columnas ampliadas en `sql/03_gold/01_tablas_gold.sql` y base reconstruida desde cero | RE6, ET1, ET2, MI1 y MI2 |
| ARIMA sin constante: con d = 0, la búsqueda compensaba la falta de media con una raíz AR unitaria. Eso equivalía a diferenciar la serie sin declararlo, en contra de ADF y KPSS | Constante obligatoria (`with_intercept=True`) y control de que las raíces AR y MA estén fuera del círculo unidad | Notebook 02: ARIMA(3,0,0) con constante y K = 7 |
| `auto_arima` se detenía a las 50 iteraciones sin converger, y el AICc castigaba sin razón a los modelos con muchos regresores | Hasta 500 iteraciones | Notebook 02: tabla de AICc por K |
| La fila de identificación del ACF y el PACF repetía la superior, porque centrar la serie no cambia la ACF | ACF y PACF del resto tras quitar Fourier y feriados, que es lo que identifica p y q | Figura del notebook 02: el PACF se corta en el rezago 3 |
| El intervalo del total de 13 semanas de Prophet sumaba los límites semanales | Intervalo calculado con las muestras predictivas | Notebook 01 |
| No se comparaba Prophet con el ingenuo en la validación cruzada | Ingenuo evaluado en los mismos 7 cortes: WAPE de 18,17 % frente a 15,83 % de Prophet | §7.3 del informe |
| Los nombres de los segmentos de k-means dependían del orden de las filas | Segmentos numerados por venta | Notebook 03 |
| El árbol se evaluaba solo con un umbral global | Evaluación por nivel de riesgo (Alto, Medio y Bajo) frente a la regla simple | Notebook 04 y Tabla 19 del informe |
| El aviso de KPSS de statsmodels imprimía en el notebook 02 una ruta local con el usuario de Windows | El aviso se captura y se informa sin rutas | RE5. Dos ejecuciones del notebook 02 dejaron los resultados de Oro idénticos |
| Quedaban menciones a «SARIMA» en el diccionario y en el análisis inicial, aunque el modelo es un ARIMA con términos de Fourier | Textos corregidos. La columna `probabilidad` del árbol se describe como puntaje de riesgo | BD8. Las menciones que quedan explican por qué no se usó SARIMA |
| Diapositivas con barras negativas sin relleno, cifras partidas entre líneas y círculos vacíos de la plantilla | Corregido y PDF exportado de nuevo | DO4 |

### Hallazgos de la revisión externa (2026-12-06)

El hallazgo 1 (repositorio, commits, etiqueta y acceso del docente) queda en manos del grupo: sección 7, puntos 3 a 6. Los demás se corrigieron en el código que los genera (`_trabajo_generadores` para notebooks, Power BI y documentos) y en los archivos generados. La auditoría suma seis comprobaciones, PR1 a PR6, que repiten estas pruebas en cada ejecución.

| Hallazgo | Corrección | Comprobación |
|---|---|---|
| 2 · La validación interna del árbol usaba `TimeSeriesSplit(4)` sobre filas. Un mes podía quedar a ambos lados y las etiquetas de entrenamiento, que miran 3 meses adelante, se solapaban con la validación. El umbral se elegía con esos mismos cortes | 4 pliegues de meses completos con 3 meses de separación, los mismos para la búsqueda y para el umbral, con un `assert` que lo comprueba. Árbol reentrenado: entropía, profundidad 4, hojas de al menos 10 casos y umbral 0,935. Cifras actualizadas en Oro, informe, diapositivas, Power BI y guía | Notebook 04 sin errores. Los pliegues entrenan hasta 2022-10, 2023-05, 2023-12 y 2024-07 y validan desde 3 meses después. En la prueba: ROC-AUC 0,935, PR-AUC 0,694 y recall 0,844 en el nivel Alto |
| 3 · Una extracción interrumpida dejaba un CSV incompleto en `data/raw` y un manifiesto que ya no coincidía | `data/descargar_fuentes.py` extrae y valida todo en `data/raw/_extraccion_nueva` y solo entonces reemplaza el corte completo, con vuelta atrás si un movimiento falla | `data/probar_descargar_fuentes.py`, con datos sintéticos: tras una interrupción a mitad de un CSV o con un archivo bloqueado, el corte anterior queda idéntico byte a byte. `data/raw` no cambió (SHA-256) |
| 4 · Si la fuente corregía la historia de una tienda, un producto o un proveedor, una venta podía encontrar dos versiones vigentes y la carga de Oro fallaba | `gold.usp_cargar_oro` resuelve los hechos contra las versiones recalculadas en esa carga, reasigna ventas, instantánea mensual y resultados de minería y después borra las versiones obsoletas | `sql/05_pruebas/01_prueba_oro_correcciones.sql`, en una transacción que se deshace: la repetición no cambia ninguna fila y la corrección histórica termina sin errores |
| 5 · El notebook 02 solo comprobaba que Prophet tuviera 52 semanas de prueba, no que fueran las mismas | Comprueba las 52 fechas una por una | Notebook 02 con los mismos WAPE (13,98 %, 15,26 % y 15,61 %). Probada aparte con una serie desplazada una semana (también de 52 filas): la comprobación la rechaza |
| 6 · El Pareto de Power BI usaba `TOPN` sin desempate. Con ventas empatadas en el corte, `TOPN` devuelve a todos los empatados y la medida podía contar menos productos que la consulta C2 | Los 15 `TOPN` de la medida «Productos para el 80 % (12 meses)» desempatan por `dim_producto[producto_id]`, como C2 | PR4: 15 de 15 con desempate. Power BI da 637 productos, igual que C2. En la vista de consultas DAX, una tabla de prueba con ventas 50, 25 y 25 da 3 productos con el desempate y 2 sin él (`evidencias/actualizacion_powerbi.txt`) |
| 7 · «Solo Oro» se presentaba como una restricción, pero era una comprobación de texto que dejaba pasar `[control].[lote_carga]` | La expresión reconoce corchetes, comillas y espacios. README, guía, matriz y `ambar.py` la describen como una ayuda contra errores, no como un permiso | `python mineria\ambar.py`: la consulta de la revisión queda bloqueada y `gold.[silver_x]` pasa |
| 8 · Las descripciones de los segmentos fijaban cifras de la carga actual («41 tiendas»…), y una partición nueva habría publicado textos y políticas viejos | Las cifras de cada descripción se calculan del perfil. Si cambia el número de tiendas por grupo, el notebook 03 se detiene antes de publicar | Notebook 03 con las mismas descripciones, ahora calculadas. Probado aparte: con un reparto distinto (42, 50 y 5 tiendas) o con K = 4, el control detiene la publicación |
| 9 · Una actualización otro día podía reutilizar catálogos viejos con fecha nueva, y el perfilador tomaba el primer archivo que encontraba | Los catálogos llevan la fecha de su descarga, `--actualizar` separa la actualización de la reproducción del corte y el perfilador lee los archivos del manifiesto | Autoprueba, caso 4. El perfilado real dio un JSON y un MD idénticos a los anteriores |
| README y guía mandaban ejecutar los notebooks con `python -m jupyter nbconvert`, que en esta PC termina con código 1 sin ejecutar nada | `python -m nbconvert`, que llama a nbconvert sin pasar por el lanzador `jupyter` | Todas las ejecuciones de esta revisión usaron ese comando |
| Con el árbol reentrenado, el corte vigente no tiene tiendas en nivel Medio y la tarjeta «En nivel Medio» de la página 5 mostraba «(En blanco)» | «+ 0» en las medidas «Tiendas en nivel Alto» y «Tiendas en nivel Medio» | La página 5 del `.pbix` y de su PDF muestra 0 (`evidencias/actualizacion_powerbi.txt`) |

### Redacción revisada (2026-12-07)

| Problema | Corrección | Comprobación |
|---|---|---|
| El resumen ejecutivo, las conclusiones del informe y el notebook 02 llamaban «equivalentes» a Prophet, ARIMA y el ingenuo porque Diebold-Mariano no rechazaba la igualdad. No rechazar no demuestra equivalencia: con un solo año de prueba, la prueba tiene poca potencia | Ahora dicen que Diebold-Mariano no detecta diferencias significativas (p ≥ 0,77), que eso no demuestra que sean equivalentes y que por eso decide la regla fijada de antemano. La guía lo agrega a la pregunta 39, y el notebook 01 dice que los dos modos de Prophet dan «casi el mismo WAPE» | Informe regenerado con cada sección, tabla y figura en la misma página que antes y 25 páginas antes de los anexos (DO1). En los notebooks solo cambió ese texto; sus salidas no se tocaron |
| C6, el informe, las notas de la diapositiva 9 y el análisis inicial hablaban de «consumo por habitante», pero los datos son ventas del Estado a las tiendas con licencia, no compras de los consumidores | «Litros vendidos por habitante». C6 y las limitaciones del informe aclaran que el indicador aproxima el consumo, pero no lo mide. El archivo conserva su nombre, `06_consumo_per_capita.sql`, para no romper las referencias | C6 corre sin errores y da las mismas filas que `evidencias/consultas_resultados.txt`. Auditoría: 56 comprobaciones OK, 0 con falla |

## 9. Riesgos residuales y cómo defenderlos

| Riesgo | Explicación | Dónde se responde |
|---|---|---|
| El modelo elegido para D1 es el ingenuo estacional, no Prophet | Una regla fijada antes de ver la prueba elige el menor WAPE: ingenuo 13,98 %, Prophet 15,26 % y ARIMA 15,61 %. Diebold-Mariano no encuentra diferencias significativas (p ≥ 0,77), y en la validación cruzada gana Prophet (15,83 % frente a 18,17 %) | §7.3 del informe y guía de defensa |
| Ljung-Box rechaza a 52 rezagos (p = 0,0001) | Queda la autocorrelación con el año anterior. A 13 y 26 rezagos, que cubren el horizonte del plan, no se rechaza (p = 0,059 y 0,065) | Limitación declarada en §7.2 |
| La silueta de k-means es de 0,346 | Indica una estructura débil, pero la partición es estable: ARI de 0,992 frente a 10 semillas | §7.4 del informe |
| El nivel Alto del árbol da muchas alertas | Detecta 54 de las 64 caídas de la prueba (recall de 0,844 frente a 0,703 de la regla simple), pero solo acierta el 41,9 % de sus 129 alertas. Por eso se visita primero a las tiendas con alerta del umbral de máximo F1 (puntaje ≥ 0,935): precisión 0,804 y F1 0,713, frente a 0,652 de la regla | Tabla 19 del informe. Tabla 22, D4: si el recall baja del 70 %, se vuelve a la regla simple |
| En Python, «solo Oro» es una convención | `ambar.leer_oro` rechaza las consultas que nombran bronze, silver o control, pero la conexión usa la misma identidad que carga el DW. Un aislamiento real exige una identidad de SQL Server con permisos solo sobre `gold`. Power BI sí importa solo tablas de `gold` (PB2) | README, paso 2, y guía, pregunta 55 |
| Una partición nueva de k-means | Si cambia el número de tiendas por grupo, el notebook 03 se detiene antes de publicar: alguien tiene que revisar los nombres, las descripciones y los niveles de servicio | README, paso 3, y guía, pregunta 42 |
| La conexión confía en el certificado autofirmado de SQL Server (`AMBAR_SQL_TRUST_CERT=yes`) | Una instancia local Express no tiene certificado de una autoridad, pero el tráfico va cifrado igual. Con un certificado emitido por una autoridad se cambia a `no` | `.env.example` |
| `control.lote_carga` guarda el usuario y el equipo de cada carga | Sirven para auditar las cargas. No se publican en las evidencias ni en Power BI | En la demostración, mostrar solo `lote_id`, `estado` y `mensaje`, como en el README |
| Reconstruir en la máquina del docente | `BULK INSERT` lee los archivos desde el servidor, así que la cuenta del servicio de SQL Server debe poder leer `data\raw`. Los finales de línea ya no son un riesgo: `.gitattributes` conserva las fuentes byte a byte | README, sección «Requisitos», y `evidencias/prueba_copia_limpia.txt` |
| Repositorio de 185 MB | Ningún archivo supera los límites de GitHub, pero la primera subida puede tardar | Subirlo con tiempo antes de la fecha límite |
| La auditoría automática (`auditar.py`) es una herramienta de trabajo que no está en el repositorio | Su salida completa está en `docs/evidencias/` | — |

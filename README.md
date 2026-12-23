# Vacunación infantil y desarrollo · Pipeline ETL lakehouse

**Extracción, Transformación y Carga (ETL)** · Máster Universitario en Ciencia de Datos e IA · CUNEF Universidad · 2026-27

**Grupo:** Mariam Solano Padilla · Mailyn Jiron Arias
**Repositorio:** 

Pipeline en **Databricks Free Edition** que integra la cobertura de vacunación infantil por país (estimaciones OMS/UNICEF) con indicadores de desarrollo del Banco Mundial, desde las fuentes hasta un modelo dimensional en la capa gold.

| Entrega | Contenido | Etiqueta |
|---|---|---|
| Trabajo 1 | Ingesta (bronze), perfilado, limpieza y calidad (silver) | `entrega-t1` |
| Trabajo 2 | Modelo dimensional (gold), carga incremental, orquestación y preguntas de negocio | `entrega-t2` |

## Preguntas de negocio

1. ¿Los países con mayor PIB per cápita tienen mayor cobertura de vacunación?
2. ¿Disminuyó la cobertura durante la pandemia de COVID-19 (2020-2021) y se ha recuperado después?
3. ¿Existe relación entre la cobertura de DTP3 y la mortalidad de menores de cinco años?
4. ¿Cómo varía la cobertura según la región y el nivel de ingresos del país (clasificación de cada año)?
5. ¿Qué países sufrieron la mayor caída de DTP3 entre 2019 y 2021 y cuánto han recuperado en 2025?

## Fuentes de datos

| Fuente | Formato | Acceso | Licencia | Clave de cruce |
|---|---|---|---|---|
| Cobertura de vacunación por país y año (Our World in Data · WHO/UNICEF WUENIC) | CSV | [Our World in Data](https://ourworldindata.org/grapher/global-vaccination-coverage) | CC BY 4.0 | Código ISO3 + año |
| Países con región y nivel de ingresos (Banco Mundial) | XML | `https://api.worldbank.org/v2/country?per_page=400` | CC BY 4.0 | Código ISO3 |
| PIB per cápita, gasto sanitario per cápita y mortalidad de menores de 5 años (Banco Mundial) | JSON · API REST sin clave | `https://api.worldbank.org/v2/country/all/indicator/{indicador}` | CC BY 4.0 | Código ISO3 + año |


## Arquitectura

![Arquitectura](docs/arquitectura.png)

Lakehouse con capas medallón sobre tablas Delta en Unity Catalog (`workspace.etl_vacunacion`), enfoque ELT y procesamiento por lotes (las fuentes publican una vez al año).

| Capa | Tablas | Carga |
|---|---|---|
| Bronze | `bronze_vacunacion`, `bronze_paises`, `bronze_banco_mundial`, `bronze_reclasificaciones_ingreso` | overwrite, todo texto + `_source_file`, `_ingest_ts` |
| Silver | `silver_vacunacion`, `silver_paises`, `silver_banco_mundial`, `silver_reclasificaciones_ingreso` + cuarentenas | 12 reglas de limpieza, restricciones NOT NULL y CHECK |
| Gold | `fact_cobertura`, `fact_indicadores_pais`, `dim_pais`, `dim_fecha`, `dim_vacuna`, `gold_cobertura_region_ingreso`, `vw_cobertura` | MERGE incremental e idempotente |
| Control | `calidad_metricas`, `calidad_gold`, `pipeline_ejecuciones` | append |

## Calidad del dato (Trabajo 1)

- **Perfilado** (`02_perfilado`): filas, columnas, tipos, % de nulos y vacíos, valores distintos, mínimos y máximos, valores frecuentes y patrones de formato. Completitud de partida: 75,75 % (vacunación 69,79 %, países 82,96 %, indicadores 78,96 %).
- **12 reglas de limpieza** (R01-R12) identificadas en el código de `03_transformacion_silver`: normalización del ISO3, paso de formato ancho a largo, validación 0-100, exclusión de agregados, deduplicación por clave de negocio, etc.
- **Cuarentena:** `silver_vacunacion_cuarentena` (7.836 filas) y `silver_banco_mundial_cuarentena` (3.554), con el registro original y el motivo.
- **Restricciones Delta:** NOT NULL en `iso3` y `anio`, CHECK de cobertura entre 0 y 100 y de valores no negativos, con demostración de rechazo.
- **Métricas antes/después** (`04_metricas_calidad`, tabla `calidad_metricas`): validez del ISO3 88,35 % → 100 %, unicidad de la clave 96,6 % → 100 %, integridad referencial 87,37 % → 100 %.

## Modelo dimensional: esquema en estrella (Trabajo 2)

![Modelo en estrella](docs/modelo_estrella.png)

`fact_cobertura` está en el centro y se une directamente a `dim_pais`, `dim_fecha` y `dim_vacuna` (dimensiones desnormalizadas, sin copo de nieve). `fact_indicadores_pais` forma una segunda estrella que comparte `dim_pais` y `dim_fecha` (dimensiones conformadas).

| Tabla | Tipo | Grano / clave | SCD |
|---|---|---|---|
| `fact_cobertura` | Hechos | una fila por país × año × vacuna | — |
| `fact_indicadores_pais` | Hechos | una fila por país × año | — |
| `dim_pais` | Dimensión | `sk_pais = xxhash64(iso3, valido_desde)` | 2 (nivel de ingresos) y 1 |
| `dim_vacuna` | Dimensión | `sk_vacuna = xxhash64(codigo)` | 1 |
| `dim_fecha` | Dimensión generada, grano anual | `sk_fecha = año` | 0 |

**Medidas:** `cobertura_pct` y `brecha_objetivo_pp` no aditivas; `cumple_objetivo_90` aditiva (0/1); indicadores del Banco Mundial no aditivos.

**Controles de gold** (`07_calidad_gold`, tabla `calidad_gold`): 21 comprobaciones de unicidad del grano, claves huérfanas, sumas de control frente a silver e historia SCD2. Si alguna falla, el Job falla.

`dim_pais` guarda la historia del grupo de ingresos con las reclasificaciones reales del Banco Mundial de julio de 2024, 2025 y 2026, y cada hecho se asocia a la versión vigente el 31/12 de su año.

## Estructura del repositorio

```
notebooks/
  00_config                  parámetros (widgets), utilidades y auditoría
  01_extraccion       T1 · CSV, XML y API REST → bronze
  02_perfilado               T1 · perfilado de bronze
  03_transformacion_silver   T1 · reglas, cuarentena y silver
  04_metricas_calidad        T1 · métricas de calidad antes y después
  05_dimensiones_gold        T2 · dim_fecha, dim_vacuna, dim_pais (SCD2)
  06_hechos_gold             T2 · hechos, MERGE incremental, agregado y vista
  07_calidad_gold            T2 · controles de calidad de gold
  08_preguntas_negocio       T2 · las 5 preguntas en SQL
  09_graficos        T2 · gráficos de las preguntas (matplotlib, desde gold)
  10_diagramas               T2 · diagrama de arquitectura y modelo estrella (código)
sql/preguntas_negocio.sql    consultas de las preguntas
jobs/                        definición del Job (JSON, YAML exportado y bundle)
muestras/                    muestras de datos y lote de reclasificaciones
docs/                        Memoria.pdf, diagramas
  evidencias/                capturas de Databricks (SCD2, MERGE, calidad, Job)
  graficos/                  gráficos de las preguntas de negocio
```

## Cómo ejecutarlo

**Requisitos:** Databricks Free Edition (Serverless). Ninguna fuente necesita clave de API. Si la API del Banco Mundial no responde, `01` usa las respuestas guardadas en el volumen (fallback).

1. Crear una carpeta Git en Databricks a partir de este repositorio.
2. Ejecutar `00_config` (crea el esquema, los volúmenes y las carpetas) y subir `global-vaccination-coverage.csv` (Our World in Data) a `/Volumes/workspace/etl_vacunacion/raw/vacunacion/`. El XML de países y la API del Banco Mundial se descargan desde `01`.
3. **Trabajo 1:** ejecutar en orden `01` → `02` → `03` → `04`.
4. **Trabajo 2:** ejecutar el Job `vacunacion_lakehouse_pipeline` (definido en `jobs/`):
   `bronze (01) → silver (03) → gold_dimensiones (05) → gold_hechos (06) → calidad_gold (07)`.
   - Carga inicial: `modo = full` (hechos hasta 2023, `dim_pais` sin historia).
   - Carga incremental: `modo = incremental` (reclasificaciones hasta `fecha_proceso` y años 2024-2025). Repetirla no cambia nada (idempotente).
5. Preguntas de negocio: `08_preguntas_negocio` o `sql/preguntas_negocio.sql`. Gráficos: `09_graficos_negocio`; diagramas: `10_diagramas` (guardan los PNG en `ops/export`).

### Parámetros

| Parámetro | Por defecto | Uso |
|---|---|---|
| `catalog` | `workspace` | catálogo de Unity Catalog |
| `schema` | `etl_vacunacion` | esquema de todas las tablas y volúmenes |
| `modo` | `full` (Job: `incremental`) | `full` reconstruye gold · `incremental` hace MERGE |
| `fecha_proceso` | `2026-07-01` | reclasificaciones de ingresos que se aplican |
| `anio_corte` | `2023` | último año de la carga inicial de hechos |
| `run_id` | `{{job.run_id}}` | identificador de la ejecución en la auditoría |

## Entregables y evidencias

- **Memoria:** `docs/Memoria.pdf` (Trabajos 1 y 2).
- **Diagramas:** `docs/arquitectura_t2.png` y `docs/modelo_estrella.png` (generados con `10_diagramas`).
- **Gráficos de las preguntas:** `docs/graficos/` (generados con `09_graficos`).
- **Job:** `jobs/job_vacunacion_lakehouse.json`, `jobs/job_exportado.yml` (exportado desde la interfaz) y `jobs/databricks.yml` (bundle).
- **Capturas** en `docs/evidencias/`: grafo del Job, ejecuciones, `DESCRIBE HISTORY` de `fact_cobertura` tras la prueba de idempotencia y controles de calidad.
- **Notebooks con sus salidas** en `notebooks/`.

## Limitaciones conocidas

- La historia de grupos de ingresos solo es completa desde julio de 2024; los años anteriores usan la clasificación previa al primer cambio.
- La serie de mortalidad de menores de 5 años del Banco Mundial tiene saltos aislados en algunos países (p. ej. República Centroafricana, 424,6 ‰ en 2022 frente a 92,6 ‰ en 2023). Es el dato publicado por la fuente, no un error de la carga: se conserva y se señala en la P3.

## Gobierno del dato y seguridad

- Los datos son cifras agregadas por país: no contienen datos personales (RGPD / LOPDGDD), por lo que no hay columnas que enmascarar.
- Las tablas silver y gold llevan etiquetas de Unity Catalog (`contiene_pii = no`, licencia y dominio).
- Si se incorporaran datos individuales, las columnas personales se etiquetarían como PII y se ocultarían con máscaras de columna de Unity Catalog.
- Ningún secreto ni token en el repositorio (ver `.gitignore`).

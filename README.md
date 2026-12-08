# ETL · Trabajo 1 · Pipeline de ingesta y calidad del dato

**Máster en Ciencia de Datos e IA | CUNEF Universidad | 2026-27** <br>
Integrantes: _Mariam Solano Padilla_ y _Mailyn Jiron Arias_

## Descripción del proyecto

Este proyecto consiste en desarrollar un proceso ETL para integrar datos sobre la cobertura de vacunación infantil y algunos indicadores económicos y sanitarios de diferentes países.

Para ello, utilizamos información de la OMS, UNICEF y el Banco Mundial, que posteriormente se organiza y transforma para facilitar su análisis.

## Dominio

El proyecto se centra en analizar la cobertura de vacunación infantil a nivel mundial y su posible relación con el desarrollo económico y sanitario de cada país.

## Fuentes de datos

| Fuente | Formato | Acceso | Licencia | Clave de cruce |
|---|---|---|---|---|
| Cobertura de vacunación por país y año (Our World in Data · WHO/UNICEF WUENIC) | CSV | [Our World in Data](https://ourworldindata.org/grapher/global-vaccination-coverage) | CC BY 4.0 | Código ISO3 + año |
| Países con región y nivel de ingresos (Banco Mundial) | XML | `https://api.worldbank.org/v2/country?per_page=400` | CC BY 4.0 | Código ISO3 |
| PIB per cápita, gasto sanitario per cápita y mortalidad de menores de 5 años (Banco Mundial) | JSON · API REST sin clave | `https://api.worldbank.org/v2/country/all/indicator/{indicador}` | CC BY 4.0 | Código ISO3 + año |

## Organización de los notebooks

| Notebook | Descripción | Tablas que crea |
|---|---|---|
| `00_config` | Configuración inicial y funciones comunes | — | 
| `01_extraccion` | Carga de datos CSV, XML y API en Bronze | `bronze_vacunacion`, `bronze_paises`, `bronze_banco_mundial` |
| `02_perfilado` | Análisis de las tablas y detección de problemas de calidad | `perfilado_bronze` | 
| `03_transformacion_silver` | Limpieza, transformación y validación de los datos | `silver_*`, `silver_*_cuarentena` |
| `04_metricas_calidad` | Comparación de las métricas de calidad antes y después de la limpieza | `calidad_metricas` |

## Cómo ejecutar el proyecto

1. En Databricks Free Edition, crear una carpeta Git desde **Workspace - Create - Git folder** y conectar el repositorio.
2. Ejecutar el notebook `00_config`, donde se prepara la configuración del proyecto y se crean el esquema y los volúmenes necesarios.
3. Subir el archivo `global-vaccination-coverage.csv` a `/Volumes/workspace/etl_vacunacion/raw/vacunacion/`.
4. Ejecutar los notebooks siguiendo el orden establecido. Cada uno utiliza la configuración común mediante `%run ./00_config`.

## Parámetros de ejecución

Los siguientes parámetros permiten ajustar algunas partes del proceso:

| Notebook | Parámetro | Valor por defecto | Descripción |
|---|---|---|---|
| `00_config` | `SCHEMA` | `etl_vacunacion` | Esquema donde se crean los volúmenes y las tablas |
| `01_extraccion` | `USAR_API` | `True` | Permite utilizar la API o los archivos guardados |
| `01_extraccion` | `ANIO_INICIO`, `ANIO_FIN` | `2000`, `2024` | Rango de años solicitado a la API |
| `01_extraccion` | `INDICADORES` | 3 indicadores | Códigos de los indicadores del Banco Mundial |
| `01_extraccion` | `POR_PAGINA` | `1000` | Número de registros por página de la API |

La API del Banco Mundial no requiere una clave de acceso.

**Archivos de respaldo:** las respuestas de la API se guardan en la carpeta `raw/banco_mundial/`. Si la API no responde, el proceso puede utilizar esos archivos y registrar el origen de los datos en la columna `origen`.

## Estructura del proyecto

- `notebooks/`: contiene los notebooks organizados según el orden de ejecución.
- `docs/`: contiene la documentación del proyecto.
- `muestras/`: contiene pequeñas muestras de datos para realizar pruebas.

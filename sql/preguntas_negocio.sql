-- Preguntas de negocio sobre gold (esquema workspace.etl_vacunacion)

-- P1. ¿Los países con mayor PIB per cápita tienen mayor cobertura de vacunación?
-- Se agrupan los países en cuartiles de PIB per cápita de 2022 (NTILE) y se compara su cobertura media de DTP3.
-- Cruza las dos tablas de hechos por país y año (dimensiones conformadas).
WITH base AS (
  SELECT
    v.codigo AS vacuna,
    i.iso3,
    i.pib_per_capita_usd,
    c.cobertura_pct
  FROM fact_indicadores_pais i
  JOIN fact_cobertura c
    ON i.iso3 = c.iso3
   AND i.anio = c.anio
  JOIN dim_vacuna v
    ON c.sk_vacuna = v.sk_vacuna
  WHERE i.anio = 2022
    AND i.pib_per_capita_usd IS NOT NULL
    AND c.cobertura_pct IS NOT NULL
),
cuartiles AS (
  SELECT *,
         NTILE(4) OVER (
           PARTITION BY vacuna
           ORDER BY pib_per_capita_usd
         ) AS cuartil_pib
  FROM base
),
correlacion AS (
  SELECT vacuna,
         CORR(pib_per_capita_usd, cobertura_pct) AS correlacion_pib_cobertura
  FROM base
  GROUP BY vacuna
)
SELECT
  q.vacuna,
  q.cuartil_pib,
  COUNT(*) AS paises,
  ROUND(MIN(q.pib_per_capita_usd), 0) AS pib_min_usd,
  ROUND(MAX(q.pib_per_capita_usd), 0) AS pib_max_usd,
  ROUND(AVG(q.cobertura_pct), 1) AS cobertura_media,
  ROUND(MAX(c.correlacion_pib_cobertura), 3) AS correlacion_pib_cobertura
FROM cuartiles q
JOIN correlacion c
  ON q.vacuna = c.vacuna
GROUP BY q.vacuna, q.cuartil_pib
ORDER BY q.vacuna, q.cuartil_pib;

-- P1 (correlación). La correlación se calcula por vacuna para medir la relación entre ambas variables en 2022.
-- Valores cercanos a 1: relación positiva fuerte; cercanos a 0: sin relación lineal.
WITH base AS (
  SELECT
    v.codigo AS vacuna,
    i.iso3,
    i.pib_per_capita_usd,
    c.cobertura_pct
  FROM fact_indicadores_pais i
  JOIN fact_cobertura c
    ON i.iso3 = c.iso3
   AND i.anio = c.anio
  JOIN dim_vacuna v
    ON c.sk_vacuna = v.sk_vacuna
  WHERE i.anio = 2022
    AND i.pib_per_capita_usd IS NOT NULL
)
SELECT vacuna,
       COUNT(*)                                                AS paises,
       ROUND(CORR(LN(pib_per_capita_usd), cobertura_pct), 2)  AS correlacion_log_pib
FROM base
GROUP BY vacuna
ORDER BY correlacion_log_pib DESC;

-- P2. ¿Disminuyó la cobertura durante la pandemia de COVID-19 (2020-2021) y se ha recuperado después?
-- Cobertura media por vacuna y año; LAG da la variación frente al año anterior
-- y la ventana sobre 2019 da la distancia al nivel previo a la pandemia.
WITH anual AS (
  SELECT
    vacuna,
    anio,
    ROUND(AVG(cobertura_pct), 2) AS cobertura_media,
    COUNT(DISTINCT iso3) AS n_paises
  FROM vw_cobertura
  WHERE anio BETWEEN 2019 AND 2025
  GROUP BY vacuna, anio
)
SELECT
  vacuna,
  anio,
  cobertura_media,
  n_paises,
  ROUND(
    cobertura_media - LAG(cobertura_media) OVER (
      PARTITION BY vacuna ORDER BY anio
    ), 2
  ) AS variacion_pp,
  ROUND(
    cobertura_media - MAX(
      CASE WHEN anio = 2019 THEN cobertura_media END
    ) OVER (PARTITION BY vacuna), 2
  ) AS diferencia_vs_2019_pp
FROM anual
ORDER BY vacuna, anio;

-- P2. ¿Qué países sufrieron la mayor caída de DTP3 entre 2019 y 2021 y cuánto han recuperado en 2025?
-- RANK ordena los países por la caída; se muestran los diez primeros.
WITH dtp3 AS (
  SELECT iso3, pais, region,
         MAX(CASE WHEN anio = 2019 THEN cobertura_pct END) AS c2019,
         MAX(CASE WHEN anio = 2021 THEN cobertura_pct END) AS c2021,
         MAX(CASE WHEN anio = 2025 THEN cobertura_pct END) AS c2025
  FROM vw_cobertura
  WHERE vacuna = 'DTP3'
    AND anio IN (2019, 2021, 2025)
  GROUP BY iso3, pais, region
)
SELECT *
FROM (
  SELECT pais, region, c2019, c2021, c2025,
         ROUND(c2019 - c2021, 1) AS caida_pp,
         ROUND(c2025 - c2021, 1) AS recuperacion_pp,
         CASE WHEN c2025 >= c2019 THEN 'Recuperado' ELSE 'Por debajo de 2019' END AS situacion,
         RANK() OVER (ORDER BY c2019 - c2021 DESC) AS puesto
  FROM dtp3
  WHERE c2019 IS NOT NULL
    AND c2021 IS NOT NULL
)
WHERE puesto <= 10
ORDER BY puesto;

-- P3. ¿Existe relación entre la cobertura de DTP3 y la mortalidad de menores de cinco años?
-- Para varios años se calcula la correlación entre países y la mortalidad media
-- de los países que alcanzan el 90 % de DTP3 frente a los que no.
WITH base AS (
  SELECT c.anio, c.iso3,
         c.cobertura_pct               AS dtp3,
         i.mortalidad_menores_5_x1000  AS mortalidad
  FROM fact_cobertura c
  JOIN dim_vacuna v
    ON c.sk_vacuna = v.sk_vacuna
   AND v.codigo = 'DTP3'
  JOIN fact_indicadores_pais i
    ON i.iso3 = c.iso3
   AND i.anio = c.anio
  WHERE i.mortalidad_menores_5_x1000 IS NOT NULL
)
SELECT anio,
       COUNT(*)                                                 AS paises,
       ROUND(CORR(dtp3, mortalidad), 2)                         AS correlacion,
       ROUND(AVG(CASE WHEN dtp3 >= 90 THEN mortalidad END), 1)  AS mortalidad_dtp3_90_o_mas,
       ROUND(AVG(CASE WHEN dtp3 <  90 THEN mortalidad END), 1)  AS mortalidad_dtp3_menos_90
FROM base
WHERE anio IN (2000, 2005, 2010, 2015, 2019, 2021, 2023)
GROUP BY anio
ORDER BY anio;

-- P4. ¿Cómo varía la cobertura según el nivel de ingresos del país?
-- Usa la historia SCD2: f.sk_pais apunta a la versión del país vigente el 31/12 de cada año.
-- Se compara con la clasificación actual (es_actual) para ver qué cambia.
WITH dtp3 AS (
  SELECT f.iso3, f.anio, f.sk_pais, f.cobertura_pct
  FROM fact_cobertura f
  JOIN dim_vacuna v
    ON f.sk_vacuna = v.sk_vacuna
  WHERE v.codigo = 'DTP3'
    AND f.anio IN (2023, 2024, 2025)
),
clasif_anio AS (
  SELECT d.anio, p.nivel_ingresos, ROUND(AVG(d.cobertura_pct), 2) AS media, COUNT(*) AS paises
  FROM dtp3 d
  JOIN dim_pais p ON d.sk_pais = p.sk_pais
  GROUP BY d.anio, p.nivel_ingresos
),
clasif_actual AS (
  SELECT d.anio, p.nivel_ingresos, ROUND(AVG(d.cobertura_pct), 2) AS media, COUNT(*) AS paises
  FROM dtp3 d
  JOIN dim_pais p ON d.iso3 = p.iso3 AND p.es_actual
  GROUP BY d.anio, p.nivel_ingresos
)
SELECT COALESCE(a.anio, b.anio)                     AS anio,
       COALESCE(a.nivel_ingresos, b.nivel_ingresos) AS nivel_ingresos,
       a.paises AS paises_clasif_anio,   a.media AS dtp3_media_clasif_anio,
       b.paises AS paises_clasif_actual, b.media AS dtp3_media_clasif_actual,
       ROUND(a.media - b.media, 2)                  AS diferencia_pp
FROM clasif_anio a
FULL OUTER JOIN clasif_actual b
  ON a.anio = b.anio
 AND a.nivel_ingresos = b.nivel_ingresos
ORDER BY anio, nivel_ingresos;

-- P4 (región). Cobertura de DTP3 en 2025 por región y nivel de ingresos del año.
-- Se lee del agregado gold_cobertura_region_ingreso, ya calculado en la capa gold.
SELECT region, nivel_ingresos_anio, n_paises, cobertura_media, cobertura_mediana, paises_objetivo_90
FROM gold_cobertura_region_ingreso
WHERE vacuna = 'DTP3'
  AND anio = 2025
ORDER BY region, cobertura_media DESC;

-- P5. ¿Qué países sufrieron la mayor caída de DTP3 entre 2019 y 2021 y cuánto han recuperado en 2025?
-- RANK ordena los países por la caída; se muestran los diez primeros.
WITH dtp3 AS (
  SELECT iso3, pais, region,
         MAX(CASE WHEN anio = 2019 THEN cobertura_pct END) AS c2019,
         MAX(CASE WHEN anio = 2021 THEN cobertura_pct END) AS c2021,
         MAX(CASE WHEN anio = 2025 THEN cobertura_pct END) AS c2025
  FROM vw_cobertura
  WHERE vacuna = 'DTP3'
    AND anio IN (2019, 2021, 2025)
  GROUP BY iso3, pais, region
)
SELECT *
FROM (
  SELECT pais, region, c2019, c2021, c2025,
         ROUND(c2019 - c2021, 1) AS caida_pp,
         ROUND(c2025 - c2021, 1) AS recuperacion_pp,
         CASE WHEN c2025 >= c2019 THEN 'Recuperado' ELSE 'Por debajo de 2019' END AS situacion,
         RANK() OVER (ORDER BY c2019 - c2021 DESC) AS puesto
  FROM dtp3
  WHERE c2019 IS NOT NULL
    AND c2021 IS NOT NULL
)
WHERE puesto <= 10
ORDER BY puesto;

-- Trabajo 2 · Preguntas de negocio sobre gold
-- Las cuatro consultas siguen las preguntas definidas en el apartado 2 de la memoria.

-- P1. ¿Los países con mayor PIB per cápita tienen mayor cobertura de vacunación?
-- Se comparan los países por cuartiles de PIB per cápita en 2022.
-- La correlación se calcula por vacuna para medir la relación entre ambas variables.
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


-- P2. ¿Disminuyó la cobertura durante la pandemia de COVID-19 (2020-2021) y se ha recuperado después?
-- Se compara la cobertura media anual con 2019 como referencia.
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


-- P3. ¿Existe relación entre la cobertura de DTP3 y la mortalidad de menores de cinco años?
-- Se comparan ambas variables para los países con datos disponibles en 2022.
WITH base AS (
  SELECT
    i.iso3,
    i.mortalidad_menores_5_x1000,
    c.cobertura_pct
  FROM fact_indicadores_pais i
  JOIN fact_cobertura c
    ON i.iso3 = c.iso3
   AND i.anio = c.anio
  JOIN dim_vacuna v
    ON c.sk_vacuna = v.sk_vacuna
  WHERE i.anio = 2022
    AND v.codigo = 'DTP3'
    AND i.mortalidad_menores_5_x1000 IS NOT NULL
    AND c.cobertura_pct IS NOT NULL
)
SELECT
  COUNT(*) AS paises,
  ROUND(
    CORR(cobertura_pct, mortalidad_menores_5_x1000), 3
  ) AS correlacion_cobertura_mortalidad,
  ROUND(AVG(cobertura_pct), 1) AS cobertura_media_dtp3,
  ROUND(AVG(mortalidad_menores_5_x1000), 1) AS mortalidad_media_menores_5
FROM base;


-- P4. ¿Cómo varía la cobertura según la región y el nivel de ingresos del país?
-- Se utiliza el agregado de gold para comparar regiones y grupos de ingresos en 2025.
SELECT
  region,
  nivel_ingresos_anio AS nivel_ingresos,
  vacuna,
  n_paises,
  cobertura_media,
  cobertura_mediana,
  paises_objetivo_90
FROM gold_cobertura_region_ingreso
WHERE anio = 2025
ORDER BY region, nivel_ingresos, vacuna;

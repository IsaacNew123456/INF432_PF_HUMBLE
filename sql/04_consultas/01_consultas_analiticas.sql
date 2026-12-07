-- ============================================================================
-- INF432 · Proyecto Final · Grupo Humble
-- Script: 01_consultas_analiticas.sql
-- Propósito: Consultas analíticas OLAP sobre la capa Oro (ROLLUP, CUBE y
--            funciones de ventana) vinculadas a las decisiones D1, D2 y D3.
-- ============================================================================

USE DW_Humble_Final;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- ============================================================================
-- C1 (Apoya Decisión D1): Subtotales jerárquicos con ROLLUP por año, trimestre
-- y clase de atención para planificar capacidad y presupuesto por servicio.
-- ============================================================================
SELECT
    CASE WHEN GROUPING(df.anio) = 1 THEN 'TOTAL_GENERAL' ELSE CAST(df.anio AS VARCHAR(10)) END AS anio,
    CASE WHEN GROUPING(df.trimestre) = 1 THEN 'Subtotal_Anio' ELSE CONCAT('T', df.trimestre) END AS trimestre,
    CASE WHEN GROUPING(dta.encounter_class) = 1 THEN 'Todas_Clases' ELSE dta.encounter_class END AS clase_atencion,
    COUNT(*) AS total_atenciones,
    SUM(fa.costo_total_reclamo) AS costo_total_usd,
    AVG(fa.costo_total_reclamo) AS costo_promedio_usd
FROM gold.Fact_Atenciones fa
INNER JOIN gold.Dim_Fecha df ON fa.fecha_sk = df.fecha_sk
INNER JOIN gold.Dim_Tipo_Atencion dta ON fa.tipo_atencion_sk = dta.tipo_atencion_sk
WHERE df.anio BETWEEN 2018 AND 2021
GROUP BY ROLLUP (df.anio, df.trimestre, dta.encounter_class)
ORDER BY GROUPING(df.anio), df.anio, GROUPING(df.trimestre), df.trimestre, GROUPING(dta.encounter_class), costo_total_usd DESC;
GO

-- ============================================================================
-- C2 (Apoya Decisión D1): Variación intermensual e interanual con LAG() sobre
-- la demanda mensual de atenciones (2019-2022-01).
-- ============================================================================
WITH mensual AS (
    SELECT
        anio_mes,
        total_atenciones,
        costo_total,
        LAG(total_atenciones, 1) OVER (ORDER BY anio_mes) AS atenciones_mes_ant,
        LAG(total_atenciones, 12) OVER (ORDER BY anio_mes) AS atenciones_anio_ant,
        AVG(CAST(total_atenciones AS DECIMAL(10,2))) OVER (ORDER BY anio_mes ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) AS media_movil_3m
    FROM gold.vw_serie_mensual_atenciones
)
SELECT
    anio_mes,
    total_atenciones,
    atenciones_mes_ant,
    CAST(ROUND(100.0 * (total_atenciones - atenciones_mes_ant) / NULLIF(atenciones_mes_ant, 0), 2) AS DECIMAL(8,2)) AS var_mensual_pct,
    atenciones_anio_ant,
    CAST(ROUND(100.0 * (total_atenciones - atenciones_anio_ant) / NULLIF(atenciones_anio_ant, 0), 2) AS DECIMAL(8,2)) AS var_interanual_pct,
    CAST(ROUND(media_movil_3m, 2) AS DECIMAL(10,2)) AS media_movil_3m,
    costo_total
FROM mensual
WHERE anio_mes >= '2019-01'
ORDER BY anio_mes;
GO

-- ============================================================================
-- C3 (Apoya Decisión D2 y D3): Ranking con RANK() y Pareto acumulado con
-- SUM() OVER() de los procedimientos clínicos de mayor impacto financiero.
-- ============================================================================
WITH proc_agg AS (
    SELECT
        dpr.snomed_code,
        dpr.snomed_description,
        COUNT(*) AS cantidad_procedimientos,
        SUM(fp.costo_base) AS costo_acumulado,
        AVG(fp.costo_base) AS costo_promedio
    FROM gold.Fact_Procedimientos fp
    INNER JOIN gold.Dim_Procedimiento dpr ON fp.procedimiento_sk = dpr.procedimiento_sk
    WHERE dpr.procedimiento_sk <> -1
    GROUP BY dpr.snomed_code, dpr.snomed_description
)
SELECT TOP 15
    RANK() OVER (ORDER BY costo_acumulado DESC) AS ranking_costo,
    DENSE_RANK() OVER (ORDER BY cantidad_procedimientos DESC) AS ranking_frecuencia,
    snomed_code,
    snomed_description,
    cantidad_procedimientos,
    costo_acumulado,
    CAST(ROUND(costo_promedio, 2) AS DECIMAL(12,2)) AS costo_promedio,
    CAST(ROUND(100.0 * SUM(costo_acumulado) OVER (ORDER BY costo_acumulado DESC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
               / SUM(costo_acumulado) OVER (), 2) AS DECIMAL(6,2)) AS pareto_costo_pct
FROM proc_agg
ORDER BY ranking_costo;
GO

-- ============================================================================
-- C4 (Apoya Decisión D3): Análisis OLAP con CUBE de riesgo financiero
-- (% de atenciones con cobertura < 50%) según tipo de aseguradora y clase.
-- ============================================================================
SELECT
    CASE WHEN GROUPING(da.payer_type) = 1 THEN 'TODOS_TIPOS' ELSE da.payer_type END AS tipo_aseguradora,
    CASE WHEN GROUPING(dta.encounter_class) = 1 THEN 'TODAS_CLASES' ELSE dta.encounter_class END AS clase_atencion,
    COUNT(*) AS total_atenciones,
    SUM(CAST(fa.tiene_riesgo_financiero AS INT)) AS atenciones_en_riesgo,
    CAST(ROUND(100.0 * SUM(CAST(fa.tiene_riesgo_financiero AS INT)) / COUNT(*), 2) AS DECIMAL(6,2)) AS tasa_riesgo_pct,
    SUM(fa.saldo_no_cubierto) AS saldo_no_cubierto_usd
FROM gold.Fact_Atenciones fa
INNER JOIN gold.Dim_Aseguradora da ON fa.aseguradora_sk = da.aseguradora_sk
INNER JOIN gold.Dim_Tipo_Atencion dta ON fa.tipo_atencion_sk = dta.tipo_atencion_sk
GROUP BY CUBE (da.payer_type, dta.encounter_class)
ORDER BY GROUPING(da.payer_type), GROUPING(dta.encounter_class), tasa_riesgo_pct DESC;
GO

-- ============================================================================
-- C5 (Apoya Decisión D2): Concentración de gasto por paciente usando NTILE(4)
-- y porcentaje acumulado con funciones de ventana.
-- ============================================================================
WITH pac_gasto AS (
    SELECT
        dp.paciente_sk,
        dp.patient_code,
        dp.grupo_etario,
        COUNT(fa.atencion_sk) AS total_atenciones,
        SUM(fa.costo_total_reclamo) AS gasto_total,
        AVG(fa.porcentaje_cobertura) AS cobertura_prom_pct
    FROM gold.Fact_Atenciones fa
    INNER JOIN gold.Dim_Paciente dp ON fa.paciente_sk = dp.paciente_sk
    WHERE dp.paciente_sk <> -1 AND dp.es_vigente = 1
    GROUP BY dp.paciente_sk, dp.patient_code, dp.grupo_etario
),
cuartiles AS (
    SELECT
        *,
        NTILE(4) OVER (ORDER BY gasto_total DESC) AS cuartil_gasto
    FROM pac_gasto
)
SELECT
    cuartil_gasto,
    COUNT(*) AS cantidad_pacientes,
    SUM(total_atenciones) AS total_atenciones,
    SUM(gasto_total) AS gasto_cuartil_usd,
    CAST(ROUND(100.0 * SUM(gasto_total) / SUM(SUM(gasto_total)) OVER (), 2) AS DECIMAL(6,2)) AS participacion_gasto_pct,
    CAST(ROUND(AVG(cobertura_prom_pct), 2) AS DECIMAL(6,2)) AS cobertura_promedio_pct
FROM cuartiles
GROUP BY cuartil_gasto
ORDER BY cuartil_gasto;
GO

-- ============================================================================
-- C6 (Apoya Decisión D1 · Integración Fuente 2): Efecto de feriados y clima
-- de Boston sobre la demanda diaria promedio de atenciones.
-- ============================================================================
WITH diario AS (
    SELECT
        df.fecha,
        df.es_feriado,
        df.condicion_climatica,
        COUNT(fa.atencion_sk) AS atenciones_dia
    FROM gold.Dim_Fecha df
    LEFT JOIN gold.Fact_Atenciones fa ON df.fecha_sk = fa.fecha_sk
    WHERE df.fecha BETWEEN '2011-01-01' AND '2022-01-31'
    GROUP BY df.fecha, df.es_feriado, df.condicion_climatica
)
SELECT
    CASE WHEN GROUPING(es_feriado) = 1 THEN 'TODOS_LOS_DIAS' WHEN es_feriado = 1 THEN 'Feriado' ELSE 'Día normal' END AS tipo_dia,
    CASE WHEN GROUPING(condicion_climatica) = 1 THEN 'TODAS_CONDICIONES' ELSE condicion_climatica END AS condicion_climatica,
    COUNT(*) AS cantidad_dias,
    SUM(atenciones_dia) AS total_atenciones,
    CAST(ROUND(AVG(CAST(atenciones_dia AS DECIMAL(10,2))), 2) AS DECIMAL(8,2)) AS promedio_diario_atenciones
FROM diario
GROUP BY ROLLUP (es_feriado, condicion_climatica)
ORDER BY GROUPING(es_feriado), es_feriado DESC, GROUPING(condicion_climatica), promedio_diario_atenciones DESC;
GO

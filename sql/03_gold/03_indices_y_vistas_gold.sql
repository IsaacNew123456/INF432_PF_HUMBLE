-- ============================================================================
-- INF432 · Proyecto Final · Grupo Humble
-- Script: 03_indices_y_vistas_gold.sql
-- Propósito: Índices físicos sobre claves foráneas/atributos de consulta y
--            vistas analíticas de la capa Oro que alimentan Python y Power BI.
-- ============================================================================

USE DW_Humble_Final;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- ============================================================================
-- ÍNDICES FÍSICOS DE RENDIMIENTO EN CAPA ORO
-- ============================================================================
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_FactAtenciones_Fecha' AND object_id = OBJECT_ID(N'gold.Fact_Atenciones'))
    CREATE NONCLUSTERED INDEX IX_FactAtenciones_Fecha ON gold.Fact_Atenciones (fecha_sk) INCLUDE (costo_total_reclamo, cobertura_aseguradora, tiene_riesgo_financiero);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_FactAtenciones_Paciente' AND object_id = OBJECT_ID(N'gold.Fact_Atenciones'))
    CREATE NONCLUSTERED INDEX IX_FactAtenciones_Paciente ON gold.Fact_Atenciones (paciente_sk) INCLUDE (costo_total_reclamo, porcentaje_cobertura);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_FactAtenciones_Aseguradora' AND object_id = OBJECT_ID(N'gold.Fact_Atenciones'))
    CREATE NONCLUSTERED INDEX IX_FactAtenciones_Aseguradora ON gold.Fact_Atenciones (aseguradora_sk, tipo_atencion_sk);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_FactProcedimientos_Fecha' AND object_id = OBJECT_ID(N'gold.Fact_Procedimientos'))
    CREATE NONCLUSTERED INDEX IX_FactProcedimientos_Fecha ON gold.Fact_Procedimientos (fecha_sk, procedimiento_sk) INCLUDE (costo_base);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_FactProcedimientos_Paciente' AND object_id = OBJECT_ID(N'gold.Fact_Procedimientos'))
    CREATE NONCLUSTERED INDEX IX_FactProcedimientos_Paciente ON gold.Fact_Procedimientos (paciente_sk, procedimiento_sk);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_DimFecha_AnioMes' AND object_id = OBJECT_ID(N'gold.Dim_Fecha'))
    CREATE NONCLUSTERED INDEX IX_DimFecha_AnioMes ON gold.Dim_Fecha (anio_mes) INCLUDE (fecha, es_feriado, temp_mean_c);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_DimPaciente_IdVigente' AND object_id = OBJECT_ID(N'gold.Dim_Paciente'))
    CREATE NONCLUSTERED INDEX IX_DimPaciente_IdVigente ON gold.Dim_Paciente (patient_id, es_vigente);
GO

-- ============================================================================
-- VISTAS EN CAPA ORO PARA MINERÍA DE DATOS (SOLO LECTURA DESDE ORO)
-- ============================================================================

-- Vista 1: Serie mensual de atenciones médicas (Prophet y ARIMA - Decisión D1)
-- Nota: Excluye 2022-02 porque el corte fuente termina el 2022-02-05 (mes incompleto).
CREATE OR ALTER VIEW gold.vw_serie_mensual_atenciones AS
SELECT
    CAST(df.anio_mes + '-01' AS DATE) AS fecha_mes,
    df.anio_mes,
    df.anio,
    df.mes,
    COUNT(*) AS total_atenciones,
    SUM(fa.costo_total_reclamo) AS costo_total,
    SUM(fa.saldo_no_cubierto) AS saldo_no_cubierto_total,
    SUM(CAST(df.es_feriado AS INT)) AS atenciones_en_feriado,
    AVG(df.temp_mean_c) AS temp_promedio_c
FROM gold.Fact_Atenciones fa
INNER JOIN gold.Dim_Fecha df ON fa.fecha_sk = df.fecha_sk
WHERE df.fecha_sk <> -1
  AND df.anio_mes <= '2022-01'
GROUP BY df.anio_mes, df.anio, df.mes;
GO

-- Vista 2: Perfil clínico-financiero por paciente vigente (K-Means - Decisión D2)
CREATE OR ALTER VIEW gold.vw_dataset_pacientes_clustering AS
WITH proc_pac AS (
    SELECT
        fp.paciente_sk,
        COUNT(*) AS total_procedimientos,
        COUNT(DISTINCT fp.procedimiento_sk) AS diversidad_procedimientos,
        SUM(fp.costo_base) AS costo_procedimientos
    FROM gold.Fact_Procedimientos fp
    GROUP BY fp.paciente_sk
)
SELECT
    dp.paciente_sk,
    dp.patient_code,
    dp.gender,
    dp.grupo_etario,
    dp.is_deceased,
    DATEDIFF(YEAR, dp.birth_date, ISNULL(dp.death_date, CAST('2022-02-05' AS DATE))) AS edad_referencia,
    COUNT(fa.atencion_sk) AS total_atenciones,
    SUM(CASE WHEN dta.encounter_class = 'EMERGENCY' THEN 1 ELSE 0 END) AS atenciones_emergencia,
    SUM(CASE WHEN dta.encounter_class = 'INPATIENT' THEN 1 ELSE 0 END) AS atenciones_hospitalizacion,
    SUM(CASE WHEN dta.encounter_class = 'AMBULATORY' THEN 1 ELSE 0 END) AS atenciones_ambulatorias,
    SUM(fa.costo_total_reclamo) AS costo_total_acumulado,
    SUM(fa.saldo_no_cubierto) AS saldo_no_cubierto_total,
    AVG(fa.porcentaje_cobertura) AS cobertura_promedio_pct,
    AVG(CAST(fa.duracion_minutos AS DECIMAL(10,2))) AS duracion_promedio_min,
    ISNULL(pp.total_procedimientos, 0) AS total_procedimientos,
    ISNULL(pp.diversidad_procedimientos, 0) AS diversidad_procedimientos
FROM gold.Dim_Paciente dp
INNER JOIN gold.Fact_Atenciones fa ON dp.paciente_sk = fa.paciente_sk
INNER JOIN gold.Dim_Tipo_Atencion dta ON fa.tipo_atencion_sk = dta.tipo_atencion_sk
LEFT JOIN proc_pac pp ON dp.paciente_sk = pp.paciente_sk
WHERE dp.paciente_sk <> -1
  AND dp.es_vigente = 1
GROUP BY
    dp.paciente_sk, dp.patient_code, dp.gender, dp.grupo_etario, dp.is_deceased,
    dp.birth_date, dp.death_date, pp.total_procedimientos, pp.diversidad_procedimientos;
GO

-- Vista 3: Atenciones para clasificación de riesgo financiero (Árbol de Decisión - Decisión D3)
-- Nota: No incluye columnas de cobertura/saldo real para evitar data leakage.
CREATE OR ALTER VIEW gold.vw_dataset_riesgo_cobertura AS
SELECT
    fa.atencion_sk,
    df.fecha AS fecha_atencion,
    df.anio,
    df.trimestre,
    df.mes,
    df.es_fin_de_semana,
    df.es_feriado,
    df.condicion_climatica,
    ISNULL(df.temp_mean_c, 10.0) AS temp_mean_c,
    dta.encounter_class,
    dta.snomed_code,
    da.payer_name,
    da.payer_type,
    dp.gender,
    dp.marital_status,
    dp.grupo_etario,
    DATEDIFF(YEAR, dp.birth_date, df.fecha) AS edad_al_ingreso,
    fa.duracion_minutos,
    fa.costo_base,
    fa.tiene_riesgo_financiero
FROM gold.Fact_Atenciones fa
INNER JOIN gold.Dim_Fecha df ON fa.fecha_sk = df.fecha_sk
INNER JOIN gold.Dim_Tipo_Atencion dta ON fa.tipo_atencion_sk = dta.tipo_atencion_sk
INNER JOIN gold.Dim_Aseguradora da ON fa.aseguradora_sk = da.aseguradora_sk
INNER JOIN gold.Dim_Paciente dp ON fa.paciente_sk = dp.paciente_sk
WHERE fa.paciente_sk <> -1
  AND df.fecha_sk <> -1;
GO

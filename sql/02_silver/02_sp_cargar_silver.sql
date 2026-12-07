-- ============================================================================
-- INF432 · Proyecto Final · Grupo Humble
-- Script: 02_sp_cargar_silver.sql
-- Propósito: Limpieza, tipado, estandarización, eliminación de PII,
--            deduplicación, registro de rechazos y cifras de control (Plata).
-- ============================================================================

USE DW_Humble_Final;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE silver.sp_cargar_silver
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @id_ejecucion INT;
    DECLARE @leidas INT, @rechazadas INT, @cargadas INT;
    DECLARE @sum_orig DECIMAL(18,2), @sum_dest DECIMAL(18,2);

    INSERT INTO control.bitacora_etl (capa, procedimiento, estado, mensaje)
    VALUES ('SILVER', 'silver.sp_cargar_silver', 'INICIADO', N'Inicio de transformación Bronce -> Plata');
    SET @id_ejecucion = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;
        TRUNCATE TABLE silver.procedures;
        TRUNCATE TABLE silver.encounters;
        TRUNCATE TABLE silver.patients;
        TRUNCATE TABLE silver.payers;
        TRUNCATE TABLE silver.organizations;
        TRUNCATE TABLE silver.us_holidays;
        TRUNCATE TABLE silver.boston_weather;

        -- ====================================================================
        -- 1. PACIENTES (Eliminación de PII, formato dd-mm-yyyy, ZIP 5 dígitos)
        -- ====================================================================
        IF OBJECT_ID('tempdb..#pat_stage') IS NOT NULL DROP TABLE #pat_stage;
        SELECT
            LTRIM(RTRIM(Id)) AS raw_id,
            TRY_CAST(LTRIM(RTRIM(Id)) AS UNIQUEIDENTIFIER) AS patient_id,
            TRY_CONVERT(DATE, LTRIM(RTRIM(BIRTHDATE)), 105) AS birth_date,
            TRY_CONVERT(DATE, NULLIF(LTRIM(RTRIM(DEATHDATE)), N''), 105) AS death_date,
            CASE UPPER(LTRIM(RTRIM(MARITAL)))
                WHEN 'M' THEN 'Casado'
                WHEN 'S' THEN 'Soltero'
                ELSE 'No informado'
            END AS marital_status,
            ISNULL(NULLIF(UPPER(LTRIM(RTRIM(RACE))), ''), 'NO_INFORMADO') AS race,
            ISNULL(NULLIF(UPPER(LTRIM(RTRIM(ETHNICITY))), ''), 'NO_INFORMADO') AS ethnicity,
            CASE UPPER(LTRIM(RTRIM(GENDER)))
                WHEN 'M' THEN 'M'
                WHEN 'F' THEN 'F'
                ELSE 'U'
            END AS gender,
            ISNULL(NULLIF(LTRIM(RTRIM(CITY)), N''), N'Desconocida') AS city,
            ISNULL(NULLIF(LTRIM(RTRIM([STATE])), N''), N'Desconocido') AS [state],
            ISNULL(NULLIF(LTRIM(RTRIM(COUNTY)), N''), N'Desconocido') AS county,
            CASE
                WHEN TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM(ZIP)), N'') AS FLOAT) AS INT) IS NULL THEN '00000'
                ELSE RIGHT('00000' + CAST(TRY_CAST(TRY_CAST(LTRIM(RTRIM(ZIP)) AS FLOAT) AS INT) AS VARCHAR(10)), 5)
            END AS zip_code,
            ROW_NUMBER() OVER (PARTITION BY TRY_CAST(LTRIM(RTRIM(Id)) AS UNIQUEIDENTIFIER) ORDER BY BIRTHDATE) AS rn
        INTO #pat_stage
        FROM bronze.patients;

        INSERT INTO control.plata_rechazos (id_ejecucion, tabla_origen, clave_natural, motivo_rechazo, detalle_registro)
        SELECT
            @id_ejecucion, 'bronze.patients', raw_id,
            CASE
                WHEN patient_id IS NULL OR birth_date IS NULL THEN N'ID o fecha de nacimiento inválida'
                WHEN death_date IS NOT NULL AND death_date < birth_date THEN N'Fecha de defunción anterior al nacimiento'
                ELSE N'Paciente duplicado'
            END,
            CONCAT(N'city=', city, N'; zip=', zip_code)
        FROM #pat_stage
        WHERE patient_id IS NULL OR birth_date IS NULL
           OR (death_date IS NOT NULL AND death_date < birth_date)
           OR rn > 1;

        SET @rechazadas = @@ROWCOUNT;

        INSERT INTO silver.patients (patient_id, patient_code, birth_date, death_date, is_deceased, marital_status, race, ethnicity, gender, city, [state], county, zip_code)
        SELECT
            patient_id,
            'PAC-' + UPPER(LEFT(REPLACE(CAST(patient_id AS VARCHAR(36)), '-', ''), 8)),
            birth_date,
            death_date,
            CASE WHEN death_date IS NOT NULL THEN 1 ELSE 0 END,
            marital_status,
            race,
            ethnicity,
            gender,
            city,
            [state],
            county,
            zip_code
        FROM #pat_stage
        WHERE patient_id IS NOT NULL
          AND birth_date IS NOT NULL
          AND (death_date IS NULL OR death_date >= birth_date)
          AND rn = 1;

        SET @cargadas = @@ROWCOUNT;
        SELECT @leidas = COUNT(*) FROM #pat_stage;
        INSERT INTO control.cifras_control (id_ejecucion, capa_origen, capa_destino, entidad, filas_leidas, filas_rechazadas, filas_cargadas, suma_origen, suma_destino)
        VALUES (@id_ejecucion, 'BRONZE', 'SILVER', 'silver.patients', @leidas, @rechazadas, @cargadas, 0, 0);

        -- ====================================================================
        -- 2. ASEGURADORAS (PAYERS)
        -- ====================================================================
        IF OBJECT_ID('tempdb..#pay_stage') IS NOT NULL DROP TABLE #pay_stage;
        SELECT
            LTRIM(RTRIM(Id)) AS raw_id,
            TRY_CAST(LTRIM(RTRIM(Id)) AS UNIQUEIDENTIFIER) AS payer_id,
            ISNULL(NULLIF(LTRIM(RTRIM([NAME])), N''), N'DESCONOCIDA') AS payer_name,
            ISNULL(NULLIF(LTRIM(RTRIM(CITY)), N''), N'No aplica') AS city,
            ISNULL(NULLIF(UPPER(LTRIM(RTRIM(STATE_HEADQUARTERED))), ''), 'N/A') AS state_hq,
            CASE
                WHEN TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM(ZIP)), N'') AS FLOAT) AS INT) IS NULL THEN '00000'
                ELSE RIGHT('00000' + CAST(TRY_CAST(TRY_CAST(LTRIM(RTRIM(ZIP)) AS FLOAT) AS INT) AS VARCHAR(10)), 5)
            END AS zip_code,
            ROW_NUMBER() OVER (PARTITION BY TRY_CAST(LTRIM(RTRIM(Id)) AS UNIQUEIDENTIFIER) ORDER BY [NAME]) AS rn
        INTO #pay_stage
        FROM bronze.payers;

        INSERT INTO control.plata_rechazos (id_ejecucion, tabla_origen, clave_natural, motivo_rechazo, detalle_registro)
        SELECT @id_ejecucion, 'bronze.payers', raw_id, N'ID nulo o duplicado', payer_name
        FROM #pay_stage
        WHERE payer_id IS NULL OR rn > 1;
        SET @rechazadas = @@ROWCOUNT;

        INSERT INTO silver.payers (payer_id, payer_name, city, state_hq, zip_code, payer_type)
        SELECT
            payer_id,
            payer_name,
            city,
            state_hq,
            zip_code,
            CASE
                WHEN UPPER(payer_name) = 'NO_INSURANCE' THEN 'Sin seguro'
                WHEN UPPER(payer_name) IN ('MEDICARE', 'MEDICAID', 'DUAL ELIGIBLE') THEN 'Público'
                ELSE 'Privado'
            END
        FROM #pay_stage
        WHERE payer_id IS NOT NULL AND rn = 1;
        SET @cargadas = @@ROWCOUNT;
        SELECT @leidas = COUNT(*) FROM #pay_stage;
        INSERT INTO control.cifras_control (id_ejecucion, capa_origen, capa_destino, entidad, filas_leidas, filas_rechazadas, filas_cargadas, suma_origen, suma_destino)
        VALUES (@id_ejecucion, 'BRONZE', 'SILVER', 'silver.payers', @leidas, @rechazadas, @cargadas, 0, 0);

        -- ====================================================================
        -- 3. ORGANIZACIONES (HOSPITAL)
        -- ====================================================================
        INSERT INTO silver.organizations (organization_id, org_name, city, [state], zip_code)
        SELECT DISTINCT
            TRY_CAST(LTRIM(RTRIM(Id)) AS UNIQUEIDENTIFIER),
            LTRIM(RTRIM([NAME])),
            LTRIM(RTRIM(CITY)),
            UPPER(LTRIM(RTRIM([STATE]))),
            RIGHT('00000' + CAST(TRY_CAST(LTRIM(RTRIM(ZIP)) AS INT) AS VARCHAR(10)), 5)
        FROM bronze.organizations
        WHERE TRY_CAST(LTRIM(RTRIM(Id)) AS UNIQUEIDENTIFIER) IS NOT NULL;

        SET @cargadas = @@ROWCOUNT;
        SELECT @leidas = COUNT(*) FROM bronze.organizations;
        INSERT INTO control.cifras_control (id_ejecucion, capa_origen, capa_destino, entidad, filas_leidas, filas_rechazadas, filas_cargadas, suma_origen, suma_destino)
        VALUES (@id_ejecucion, 'BRONZE', 'SILVER', 'silver.organizations', @leidas, @leidas - @cargadas, @cargadas, 0, 0);

        -- ====================================================================
        -- 4. ATENCIONES CLÍNICAS (ENCOUNTERS)
        -- ====================================================================
        IF OBJECT_ID('tempdb..#enc_stage') IS NOT NULL DROP TABLE #enc_stage;
        SELECT
            LTRIM(RTRIM(e.Id)) AS raw_id,
            TRY_CAST(LTRIM(RTRIM(e.Id)) AS UNIQUEIDENTIFIER) AS encounter_id,
            TRY_CONVERT(DATETIME2(0), REPLACE(REPLACE(LTRIM(RTRIM(e.[START])), 'T', ' '), 'Z', ''), 120) AS start_ts,
            TRY_CONVERT(DATETIME2(0), REPLACE(REPLACE(LTRIM(RTRIM(e.[STOP])),  'T', ' '), 'Z', ''), 120) AS stop_ts,
            TRY_CAST(LTRIM(RTRIM(e.PATIENT))      AS UNIQUEIDENTIFIER) AS patient_id,
            TRY_CAST(LTRIM(RTRIM(e.ORGANIZATION)) AS UNIQUEIDENTIFIER) AS organization_id,
            TRY_CAST(LTRIM(RTRIM(e.PAYER))        AS UNIQUEIDENTIFIER) AS payer_id,
            UPPER(LTRIM(RTRIM(e.ENCOUNTERCLASS))) AS encounter_class,
            CAST(COALESCE(TRY_CAST(LTRIM(RTRIM(e.CODE)) AS DECIMAL(20,0)), TRY_CAST(TRY_CAST(LTRIM(RTRIM(e.CODE)) AS FLOAT) AS DECIMAL(20,0))) AS VARCHAR(30)) AS snomed_code,
            LTRIM(RTRIM(e.[DESCRIPTION])) AS raw_description,
            TRY_CAST(e.BASE_ENCOUNTER_COST AS DECIMAL(12,2)) AS base_encounter_cost,
            TRY_CAST(e.TOTAL_CLAIM_COST    AS DECIMAL(12,2)) AS total_claim_cost,
            TRY_CAST(e.PAYER_COVERAGE      AS DECIMAL(12,2)) AS payer_coverage,
            ISNULL(CAST(COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM(e.REASONCODE)), '') AS DECIMAL(20,0)), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM(e.REASONCODE)), '') AS FLOAT) AS DECIMAL(20,0))) AS VARCHAR(30)), 'SIN_CODIGO') AS reason_code,
            ISNULL(NULLIF(LTRIM(RTRIM(e.REASONDESCRIPTION)), N''), N'Sin motivo registrado') AS reason_description,
            p.death_date,
            ROW_NUMBER() OVER (PARTITION BY TRY_CAST(LTRIM(RTRIM(e.Id)) AS UNIQUEIDENTIFIER) ORDER BY e.[START]) AS rn
        INTO #enc_stage
        FROM bronze.encounters e
        LEFT JOIN silver.patients p
               ON TRY_CAST(LTRIM(RTRIM(e.PATIENT)) AS UNIQUEIDENTIFIER) = p.patient_id OPTION (MAX_GRANT_PERCENT = 10, MAXDOP 1);

        -- Estandarizar 1 descripción canónica por código SNOMED
        IF OBJECT_ID('tempdb..#enc_desc_canon') IS NOT NULL DROP TABLE #enc_desc_canon;
        ;WITH freq AS (
            SELECT snomed_code, raw_description, COUNT(*) AS cnt,
                   ROW_NUMBER() OVER (PARTITION BY snomed_code ORDER BY COUNT(*) DESC, LEN(raw_description) DESC, raw_description ASC) AS rnk
            FROM #enc_stage
            WHERE snomed_code IS NOT NULL AND raw_description IS NOT NULL
            GROUP BY snomed_code, raw_description
        )
        SELECT snomed_code, raw_description AS canon_description
        INTO #enc_desc_canon
        FROM freq
        WHERE rnk = 1 OPTION (MAX_GRANT_PERCENT = 10, MAXDOP 1);

        IF OBJECT_ID('tempdb..#enc_eval') IS NOT NULL DROP TABLE #enc_eval;
        SELECT
            s.*,
            ISNULL(c.canon_description, s.raw_description) AS snomed_description,
            CASE
                WHEN s.encounter_id IS NULL OR s.start_ts IS NULL OR s.stop_ts IS NULL OR s.stop_ts < s.start_ts
                    THEN N'ID o rango de fechas inválido (STOP < START)'
                WHEN s.patient_id IS NULL OR NOT EXISTS (SELECT 1 FROM silver.patients p WHERE p.patient_id = s.patient_id)
                  OR s.payer_id IS NULL   OR NOT EXISTS (SELECT 1 FROM silver.payers py WHERE py.payer_id = s.payer_id)
                  OR s.organization_id IS NULL OR NOT EXISTS (SELECT 1 FROM silver.organizations o WHERE o.organization_id = s.organization_id)
                    THEN N'Integridad referencial fallida (paciente/aseguradora/organización)'
                WHEN s.base_encounter_cost IS NULL OR s.total_claim_cost IS NULL OR s.payer_coverage IS NULL
                  OR s.base_encounter_cost < 0 OR s.total_claim_cost < 0 OR s.payer_coverage < 0
                  OR s.payer_coverage > s.total_claim_cost
                    THEN N'Costos negativos o cobertura superior al total'
                WHEN s.death_date IS NOT NULL AND CAST(s.start_ts AS DATE) > DATEADD(DAY, 1, s.death_date)
                    THEN N'Atención registrada posterior a fecha de defunción'
                WHEN s.total_claim_cost <= 0
                    THEN N'Reclamo sin monto facturado (TOTAL_CLAIM_COST <= 0)'
                WHEN s.rn > 1
                    THEN N'Atención duplicada'
                ELSE NULL
            END AS motivo_rechazo
        INTO #enc_eval
        FROM #enc_stage s
        LEFT JOIN #enc_desc_canon c ON s.snomed_code = c.snomed_code OPTION (MAX_GRANT_PERCENT = 10, MAXDOP 1);

        INSERT INTO control.plata_rechazos (id_ejecucion, tabla_origen, clave_natural, motivo_rechazo, detalle_registro)
        SELECT
            @id_ejecucion, 'bronze.encounters', raw_id, motivo_rechazo,
            CONCAT(N'class=', encounter_class, N'; start=', CONVERT(VARCHAR(19), start_ts, 120), N'; total=', CAST(total_claim_cost AS VARCHAR(20)))
        FROM #enc_eval
        WHERE motivo_rechazo IS NOT NULL;
        SET @rechazadas = @@ROWCOUNT;

        INSERT INTO silver.encounters (
            encounter_id, start_ts, stop_ts, encounter_date, duration_minutes,
            patient_id, organization_id, payer_id, encounter_class, snomed_code, snomed_description,
            base_encounter_cost, total_claim_cost, payer_coverage, uncovered_cost, coverage_pct,
            reason_code, reason_description
        )
        SELECT
            encounter_id,
            start_ts,
            stop_ts,
            CAST(start_ts AS DATE),
            DATEDIFF(MINUTE, start_ts, stop_ts),
            patient_id,
            organization_id,
            payer_id,
            encounter_class,
            snomed_code,
            snomed_description,
            base_encounter_cost,
            total_claim_cost,
            payer_coverage,
            total_claim_cost - payer_coverage,
            CAST(ROUND((payer_coverage / total_claim_cost) * 100.0, 2) AS DECIMAL(7,4)),
            reason_code,
            reason_description
        FROM #enc_eval
        WHERE motivo_rechazo IS NULL OPTION (MAX_GRANT_PERCENT = 10, MAXDOP 1);
        SET @cargadas = @@ROWCOUNT;

        SELECT @leidas = COUNT(*),
               @sum_orig = ISNULL(SUM(CASE WHEN motivo_rechazo IS NULL THEN total_claim_cost ELSE 0 END), 0)
        FROM #enc_eval;
        SELECT @sum_dest = ISNULL(SUM(total_claim_cost), 0) FROM silver.encounters;

        INSERT INTO control.cifras_control (id_ejecucion, capa_origen, capa_destino, entidad, filas_leidas, filas_rechazadas, filas_cargadas, suma_origen, suma_destino)
        VALUES (@id_ejecucion, 'BRONZE', 'SILVER', 'silver.encounters', @leidas, @rechazadas, @cargadas, @sum_orig, @sum_dest);

        -- ====================================================================
        -- 5. PROCEDIMIENTOS CLÍNICOS (PROCEDURES)
        -- ====================================================================
        IF OBJECT_ID('tempdb..#proc_stage') IS NOT NULL DROP TABLE #proc_stage;
        SELECT
            TRY_CAST(LTRIM(RTRIM(ENCOUNTER)) AS UNIQUEIDENTIFIER) AS encounter_id,
            TRY_CAST(LTRIM(RTRIM(PATIENT))   AS UNIQUEIDENTIFIER) AS patient_id,
            TRY_CONVERT(DATETIME2(0), REPLACE(REPLACE(LTRIM(RTRIM([START])), 'T', ' '), 'Z', ''), 120) AS start_ts,
            TRY_CONVERT(DATETIME2(0), REPLACE(REPLACE(LTRIM(RTRIM([STOP])),  'T', ' '), 'Z', ''), 120) AS stop_ts,
            CAST(COALESCE(TRY_CAST(LTRIM(RTRIM(CODE)) AS DECIMAL(20,0)), TRY_CAST(TRY_CAST(LTRIM(RTRIM(CODE)) AS FLOAT) AS DECIMAL(20,0))) AS VARCHAR(30)) AS snomed_code,
            LTRIM(RTRIM([DESCRIPTION])) AS raw_description,
            TRY_CAST(BASE_COST AS DECIMAL(12,2)) AS base_cost,
            ISNULL(CAST(COALESCE(TRY_CAST(NULLIF(LTRIM(RTRIM(REASONCODE)), '') AS DECIMAL(20,0)), TRY_CAST(TRY_CAST(NULLIF(LTRIM(RTRIM(REASONCODE)), '') AS FLOAT) AS DECIMAL(20,0))) AS VARCHAR(30)), 'SIN_CODIGO') AS reason_code,
            ISNULL(NULLIF(LTRIM(RTRIM(REASONDESCRIPTION)), N''), N'Sin motivo registrado') AS reason_description,
            ROW_NUMBER() OVER (
                PARTITION BY TRY_CAST(LTRIM(RTRIM(ENCOUNTER)) AS UNIQUEIDENTIFIER),
                             TRY_CONVERT(DATETIME2(0), REPLACE(REPLACE(LTRIM(RTRIM([START])), 'T', ' '), 'Z', ''), 120),
                             CAST(COALESCE(TRY_CAST(LTRIM(RTRIM(CODE)) AS DECIMAL(20,0)), TRY_CAST(TRY_CAST(LTRIM(RTRIM(CODE)) AS FLOAT) AS DECIMAL(20,0))) AS VARCHAR(30))
                ORDER BY [STOP]
            ) AS rn
        INTO #proc_stage
        FROM bronze.procedures OPTION (MAX_GRANT_PERCENT = 10, MAXDOP 1);

        IF OBJECT_ID('tempdb..#proc_desc_canon') IS NOT NULL DROP TABLE #proc_desc_canon;
        ;WITH freqp AS (
            SELECT snomed_code, raw_description, COUNT(*) AS cnt,
                   ROW_NUMBER() OVER (PARTITION BY snomed_code ORDER BY COUNT(*) DESC, LEN(raw_description) DESC, raw_description ASC) AS rnk
            FROM #proc_stage
            WHERE snomed_code IS NOT NULL AND raw_description IS NOT NULL
            GROUP BY snomed_code, raw_description
        )
        SELECT snomed_code, raw_description AS canon_description
        INTO #proc_desc_canon
        FROM freqp
        WHERE rnk = 1 OPTION (MAX_GRANT_PERCENT = 10, MAXDOP 1);

        IF OBJECT_ID('tempdb..#proc_eval') IS NOT NULL DROP TABLE #proc_eval;
        SELECT
            s.*,
            ISNULL(c.canon_description, s.raw_description) AS snomed_description,
            CASE
                WHEN s.encounter_id IS NULL OR s.patient_id IS NULL OR s.start_ts IS NULL OR s.stop_ts IS NULL OR s.stop_ts < s.start_ts OR s.snomed_code IS NULL
                    THEN N'Campos obligatorios o fechas inválidas'
                WHEN NOT EXISTS (SELECT 1 FROM silver.encounters e WHERE e.encounter_id = s.encounter_id)
                    THEN N'Atención padre rechazada o inexistente en Plata'
                WHEN s.base_cost IS NULL OR s.base_cost < 0
                    THEN N'Costo base negativo o inválido'
                WHEN s.rn > 1
                    THEN N'Procedimiento duplicado para la misma atención y código'
                ELSE NULL
            END AS motivo_rechazo
        INTO #proc_eval
        FROM #proc_stage s
        LEFT JOIN #proc_desc_canon c ON s.snomed_code = c.snomed_code OPTION (MAX_GRANT_PERCENT = 10, MAXDOP 1);

        INSERT INTO control.plata_rechazos (id_ejecucion, tabla_origen, clave_natural, motivo_rechazo, detalle_registro)
        SELECT
            @id_ejecucion, 'bronze.procedures',
            CONCAT(CAST(encounter_id AS VARCHAR(36)), '|', snomed_code),
            motivo_rechazo,
            CONCAT(N'base_cost=', CAST(base_cost AS VARCHAR(20)), N'; desc=', LEFT(snomed_description, 100))
        FROM #proc_eval
        WHERE motivo_rechazo IS NOT NULL;
        SET @rechazadas = @@ROWCOUNT;

        INSERT INTO silver.procedures (
            encounter_id, patient_id, start_ts, stop_ts, procedure_date,
            duration_minutes, snomed_code, snomed_description, base_cost, reason_code, reason_description
        )
        SELECT
            encounter_id,
            patient_id,
            start_ts,
            stop_ts,
            CAST(start_ts AS DATE),
            DATEDIFF(MINUTE, start_ts, stop_ts),
            snomed_code,
            snomed_description,
            base_cost,
            reason_code,
            reason_description
        FROM #proc_eval
        WHERE motivo_rechazo IS NULL OPTION (MAX_GRANT_PERCENT = 10, MAXDOP 1);
        SET @cargadas = @@ROWCOUNT;

        SELECT @leidas = COUNT(*),
               @sum_orig = ISNULL(SUM(CASE WHEN motivo_rechazo IS NULL THEN base_cost ELSE 0 END), 0)
        FROM #proc_eval;
        SELECT @sum_dest = ISNULL(SUM(base_cost), 0) FROM silver.procedures;

        INSERT INTO control.cifras_control (id_ejecucion, capa_origen, capa_destino, entidad, filas_leidas, filas_rechazadas, filas_cargadas, suma_origen, suma_destino)
        VALUES (@id_ejecucion, 'BRONZE', 'SILVER', 'silver.procedures', @leidas, @rechazadas, @cargadas, @sum_orig, @sum_dest);

        -- ====================================================================
        -- 6. FERIADOS EE. UU. / MASSACHUSETTS (FUENTE JSON 2A)
        -- ====================================================================
        IF OBJECT_ID('tempdb..#hol_stage') IS NOT NULL DROP TABLE #hol_stage;
        SELECT
            [date] AS raw_date,
            TRY_CONVERT(DATE, [date], 23) AS holiday_date,
            LTRIM(RTRIM([name])) AS holiday_name,
            LTRIM(RTRIM(localName)) AS local_name,
            CASE WHEN LOWER(LTRIM(RTRIM([global]))) = 'true' THEN 1 ELSE 0 END AS is_global,
            ISNULL(counties, N'') AS counties
        INTO #hol_stage
        FROM bronze.us_holidays;

        IF OBJECT_ID('tempdb..#hol_eval') IS NOT NULL DROP TABLE #hol_eval;
        SELECT
            *,
            CASE
                WHEN holiday_date IS NULL OR holiday_date < '2011-01-01' OR holiday_date > '2022-12-31' THEN 99
                WHEN is_global = 0 AND counties NOT LIKE N'%US-MA%' THEN 98
                ELSE ROW_NUMBER() OVER (
                    PARTITION BY holiday_date, CASE WHEN is_global = 1 OR counties LIKE N'%US-MA%' THEN 1 ELSE 0 END
                    ORDER BY is_global DESC, holiday_name
                )
            END AS eval_code
        INTO #hol_eval
        FROM #hol_stage;

        INSERT INTO control.plata_rechazos (id_ejecucion, tabla_origen, clave_natural, motivo_rechazo, detalle_registro)
        SELECT
            @id_ejecucion, 'bronze.us_holidays', raw_date,
            CASE
                WHEN eval_code = 99 THEN N'Feriado fuera del período de estudio (2011-2022)'
                WHEN eval_code = 98 THEN N'Feriado estatal no aplicable a Massachusetts'
                ELSE N'Feriado duplicado en la misma fecha'
            END,
            holiday_name
        FROM #hol_eval
        WHERE eval_code > 1;
        SET @rechazadas = @@ROWCOUNT;

        INSERT INTO silver.us_holidays (holiday_date, holiday_name, local_name, is_global, scope)
        SELECT
            holiday_date, holiday_name, local_name, is_global,
            CASE WHEN is_global = 1 THEN 'Federal' ELSE 'Massachusetts' END
        FROM #hol_eval
        WHERE eval_code = 1;
        SET @cargadas = @@ROWCOUNT;

        SELECT @leidas = COUNT(*) FROM #hol_eval;
        INSERT INTO control.cifras_control (id_ejecucion, capa_origen, capa_destino, entidad, filas_leidas, filas_rechazadas, filas_cargadas, suma_origen, suma_destino)
        VALUES (@id_ejecucion, 'BRONZE', 'SILVER', 'silver.us_holidays', @leidas, @rechazadas, @cargadas, 0, 0);

        -- ====================================================================
        -- 7. CLIMA DIARIO BOSTON (FUENTE JSON 2B)
        -- ====================================================================
        INSERT INTO silver.boston_weather (weather_date, temp_mean_c, precip_mm, snow_cm, weather_condition)
        SELECT DISTINCT
            TRY_CONVERT(DATE, weather_date, 23),
            TRY_CAST(temperature_2m_mean AS DECIMAL(5,2)),
            TRY_CAST(precipitation_sum   AS DECIMAL(6,2)),
            TRY_CAST(snowfall_sum        AS DECIMAL(6,2)),
            CASE
                WHEN TRY_CAST(snowfall_sum AS DECIMAL(6,2)) > 0.50 THEN 'Nieve'
                WHEN TRY_CAST(precipitation_sum AS DECIMAL(6,2)) > 1.00 THEN 'Lluvia'
                ELSE 'Despejado'
            END
        FROM bronze.boston_weather
        WHERE TRY_CONVERT(DATE, weather_date, 23) BETWEEN '2011-01-01' AND '2022-12-31'
          AND TRY_CAST(temperature_2m_mean AS DECIMAL(5,2)) IS NOT NULL;
        SET @cargadas = @@ROWCOUNT;

        SELECT @leidas = COUNT(*) FROM bronze.boston_weather;
        INSERT INTO control.cifras_control (id_ejecucion, capa_origen, capa_destino, entidad, filas_leidas, filas_rechazadas, filas_cargadas, suma_origen, suma_destino)
        VALUES (@id_ejecucion, 'BRONZE', 'SILVER', 'silver.boston_weather', @leidas, @leidas - @cargadas, @cargadas, 0, 0);

        UPDATE control.bitacora_etl
        SET fecha_fin = SYSUTCDATETIME(),
            estado = 'COMPLETADO',
            mensaje = N'Capa Plata cargada y depurada exitosamente.'
        WHERE id_ejecucion = @id_ejecucion;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        UPDATE control.bitacora_etl
        SET fecha_fin = SYSUTCDATETIME(),
            estado = 'ERROR',
            mensaje = ERROR_MESSAGE()
        WHERE id_ejecucion = @id_ejecucion;
        THROW;
    END CATCH
END
GO

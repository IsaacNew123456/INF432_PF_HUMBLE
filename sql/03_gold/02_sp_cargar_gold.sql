-- ============================================================================
-- INF432 · Proyecto Final · Grupo Humble
-- Script: 02_sp_cargar_gold.sql
-- Propósito: Carga idempotente (re-ejecutable sin duplicar) de Plata -> Oro.
--            Genera Dim_Fecha continua, aplica SCD Tipo 1 y SCD Tipo 2,
--            carga las 2 tablas de hechos y registra cifras de control.
-- ============================================================================

USE DW_Humble_Final;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE gold.sp_cargar_gold
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @id_ejecucion INT;
    DECLARE @fecha_corte DATE = '2022-02-05';
    DECLARE @leidas INT, @cargadas INT, @nuevas_at INT = 0, @nuevas_pr INT = 0;
    DECLARE @sum_orig DECIMAL(18,2), @sum_dest DECIMAL(18,2);

    INSERT INTO control.bitacora_etl (capa, procedimiento, estado, mensaje)
    VALUES ('GOLD', 'gold.sp_cargar_gold', 'INICIADO', N'Inicio de carga Plata -> Oro');
    SET @id_ejecucion = SCOPE_IDENTITY();

    BEGIN TRY
        -- ====================================================================
        -- 1. MIEMBROS DESCONOCIDOS (-1) EN TODAS LAS DIMENSIONES
        -- ====================================================================
        IF NOT EXISTS (SELECT 1 FROM gold.Dim_Fecha WHERE fecha_sk = -1)
        BEGIN
            INSERT INTO gold.Dim_Fecha (
                fecha_sk, fecha, anio, trimestre, mes, nombre_mes, anio_mes,
                dia_mes, dia_semana, nombre_dia, es_fin_de_semana,
                es_feriado, nombre_feriado, temp_mean_c, precip_mm, snow_cm, condicion_climatica
            )
            VALUES (-1, '1900-01-01', 1900, 1, 1, 'Desconocido', '1900-01', 1, 1, 'Desconocido', 0, 0, N'No aplica', NULL, NULL, NULL, 'Desconocido');
        END

        IF NOT EXISTS (SELECT 1 FROM gold.Dim_Paciente WHERE paciente_sk = -1)
        BEGIN
            SET IDENTITY_INSERT gold.Dim_Paciente ON;
            INSERT INTO gold.Dim_Paciente (
                paciente_sk, patient_id, patient_code, birth_date, death_date, is_deceased,
                marital_status, race, ethnicity, gender, city, [state], county, zip_code,
                grupo_etario, fecha_inicio_vigencia, fecha_fin_vigencia, es_vigente
            )
            VALUES (
                -1, '00000000-0000-0000-0000-000000000000', 'PAC-DESCONOC', '1900-01-01', NULL, 0,
                'No informado', 'NO_INFORMADO', 'NO_INFORMADO', 'U', N'Desconocida', N'Desconocido', N'Desconocido', '00000',
                'Desconocido', '1900-01-01', NULL, 1
            );
            SET IDENTITY_INSERT gold.Dim_Paciente OFF;
        END

        IF NOT EXISTS (SELECT 1 FROM gold.Dim_Aseguradora WHERE aseguradora_sk = -1)
        BEGIN
            SET IDENTITY_INSERT gold.Dim_Aseguradora ON;
            INSERT INTO gold.Dim_Aseguradora (aseguradora_sk, payer_id, payer_name, payer_type, city, state_hq, zip_code)
            VALUES (-1, '00000000-0000-0000-0000-000000000000', N'Desconocida', 'Desconocido', N'Desconocida', 'N/A', '00000');
            SET IDENTITY_INSERT gold.Dim_Aseguradora OFF;
        END

        IF NOT EXISTS (SELECT 1 FROM gold.Dim_Tipo_Atencion WHERE tipo_atencion_sk = -1)
        BEGIN
            SET IDENTITY_INSERT gold.Dim_Tipo_Atencion ON;
            INSERT INTO gold.Dim_Tipo_Atencion (tipo_atencion_sk, clave_negocio, encounter_class, snomed_code, snomed_description)
            VALUES (-1, 'DESCONOCIDO|0', 'DESCONOCIDO', '0', N'Tipo de atención desconocido');
            SET IDENTITY_INSERT gold.Dim_Tipo_Atencion OFF;
        END

        IF NOT EXISTS (SELECT 1 FROM gold.Dim_Procedimiento WHERE procedimiento_sk = -1)
        BEGIN
            SET IDENTITY_INSERT gold.Dim_Procedimiento ON;
            INSERT INTO gold.Dim_Procedimiento (procedimiento_sk, snomed_code, snomed_description)
            VALUES (-1, '0', N'Procedimiento desconocido');
            SET IDENTITY_INSERT gold.Dim_Procedimiento OFF;
        END

        IF NOT EXISTS (SELECT 1 FROM gold.Dim_Organizacion WHERE organizacion_sk = -1)
        BEGIN
            SET IDENTITY_INSERT gold.Dim_Organizacion ON;
            INSERT INTO gold.Dim_Organizacion (organizacion_sk, organization_id, org_name, city, [state], zip_code)
            VALUES (-1, '00000000-0000-0000-0000-000000000000', N'Organización desconocida', N'Desconocida', 'N/A', '00000');
            SET IDENTITY_INSERT gold.Dim_Organizacion OFF;
        END

        -- ====================================================================
        -- 2. DIMENSIÓN FECHA GENERADA (2011-01-01 a 2023-12-31) + FUENTE 2 JSON
        -- ====================================================================
        IF OBJECT_ID('tempdb..#fechas_gen') IS NOT NULL DROP TABLE #fechas_gen;
        ;WITH nums AS (
            SELECT TOP (DATEDIFF(DAY, '2011-01-01', '2023-12-31') + 1)
                   ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1 AS n
            FROM sys.all_objects a
            CROSS JOIN sys.all_objects b
        ),
        cal AS (
            SELECT DATEADD(DAY, n, CAST('2011-01-01' AS DATE)) AS fecha
            FROM nums
        )
        SELECT
            CONVERT(INT, CONVERT(CHAR(8), c.fecha, 112)) AS fecha_sk,
            c.fecha,
            CAST(YEAR(c.fecha) AS SMALLINT) AS anio,
            CAST(DATEPART(QUARTER, c.fecha) AS TINYINT) AS trimestre,
            CAST(MONTH(c.fecha) AS TINYINT) AS mes,
            CASE MONTH(c.fecha)
                WHEN 1 THEN 'Enero' WHEN 2 THEN 'Febrero' WHEN 3 THEN 'Marzo'
                WHEN 4 THEN 'Abril' WHEN 5 THEN 'Mayo' WHEN 6 THEN 'Junio'
                WHEN 7 THEN 'Julio' WHEN 8 THEN 'Agosto' WHEN 9 THEN 'Septiembre'
                WHEN 10 THEN 'Octubre' WHEN 11 THEN 'Noviembre' ELSE 'Diciembre'
            END AS nombre_mes,
            CONVERT(CHAR(7), c.fecha, 120) AS anio_mes,
            CAST(DAY(c.fecha) AS TINYINT) AS dia_mes,
            CAST(((DATEDIFF(DAY, '1900-01-01', c.fecha) % 7) + 1) AS TINYINT) AS dia_semana, -- 1=Lun .. 7=Dom
            CASE ((DATEDIFF(DAY, '1900-01-01', c.fecha) % 7) + 1)
                WHEN 1 THEN 'Lunes' WHEN 2 THEN 'Martes' WHEN 3 THEN 'Miércoles'
                WHEN 4 THEN 'Jueves' WHEN 5 THEN 'Viernes' WHEN 6 THEN 'Sábado' ELSE 'Domingo'
            END AS nombre_dia,
            CASE WHEN ((DATEDIFF(DAY, '1900-01-01', c.fecha) % 7) + 1) IN (6, 7) THEN 1 ELSE 0 END AS es_fin_de_semana,
            CASE WHEN h.holiday_date IS NOT NULL THEN 1 ELSE 0 END AS es_feriado,
            ISNULL(h.holiday_name, N'Día laboral / normal') AS nombre_feriado,
            w.temp_mean_c,
            w.precip_mm,
            w.snow_cm,
            ISNULL(w.weather_condition, 'Sin dato') AS condicion_climatica
        INTO #fechas_gen
        FROM cal c
        LEFT JOIN silver.us_holidays h ON c.fecha = h.holiday_date
        LEFT JOIN silver.boston_weather w ON c.fecha = w.weather_date;

        MERGE gold.Dim_Fecha AS tgt
        USING #fechas_gen AS src
           ON tgt.fecha_sk = src.fecha_sk
        WHEN MATCHED THEN
            UPDATE SET
                tgt.es_feriado = src.es_feriado,
                tgt.nombre_feriado = src.nombre_feriado,
                tgt.temp_mean_c = src.temp_mean_c,
                tgt.precip_mm = src.precip_mm,
                tgt.snow_cm = src.snow_cm,
                tgt.condicion_climatica = src.condicion_climatica
        WHEN NOT MATCHED THEN
            INSERT (fecha_sk, fecha, anio, trimestre, mes, nombre_mes, anio_mes, dia_mes, dia_semana, nombre_dia, es_fin_de_semana, es_feriado, nombre_feriado, temp_mean_c, precip_mm, snow_cm, condicion_climatica)
            VALUES (src.fecha_sk, src.fecha, src.anio, src.trimestre, src.mes, src.nombre_mes, src.anio_mes, src.dia_mes, src.dia_semana, src.nombre_dia, src.es_fin_de_semana, src.es_feriado, src.nombre_feriado, src.temp_mean_c, src.precip_mm, src.snow_cm, src.condicion_climatica);

        -- ====================================================================
        -- 3. DIMENSIONES SCD TIPO 1 (ASEGURADORA, TIPO ATENCIÓN, PROCEDIMIENTO, ORG)
        -- ====================================================================
        MERGE gold.Dim_Aseguradora AS tgt
        USING silver.payers AS src
           ON tgt.payer_id = src.payer_id
        WHEN MATCHED THEN
            UPDATE SET tgt.payer_name = src.payer_name, tgt.payer_type = src.payer_type,
                       tgt.city = src.city, tgt.state_hq = src.state_hq, tgt.zip_code = src.zip_code
        WHEN NOT MATCHED THEN
            INSERT (payer_id, payer_name, payer_type, city, state_hq, zip_code)
            VALUES (src.payer_id, src.payer_name, src.payer_type, src.city, src.state_hq, src.zip_code);

        MERGE gold.Dim_Organizacion AS tgt
        USING silver.organizations AS src
           ON tgt.organization_id = src.organization_id
        WHEN MATCHED THEN
            UPDATE SET tgt.org_name = src.org_name, tgt.city = src.city, tgt.[state] = src.[state], tgt.zip_code = src.zip_code
        WHEN NOT MATCHED THEN
            INSERT (organization_id, org_name, city, [state], zip_code)
            VALUES (src.organization_id, src.org_name, src.city, src.[state], src.zip_code);

        ;WITH tipos_dist AS (
            SELECT DISTINCT
                CONCAT(encounter_class, '|', snomed_code) AS clave_negocio,
                encounter_class,
                snomed_code,
                snomed_description
            FROM silver.encounters
        )
        MERGE gold.Dim_Tipo_Atencion AS tgt
        USING tipos_dist AS src
           ON tgt.clave_negocio = src.clave_negocio
        WHEN MATCHED THEN
            UPDATE SET tgt.snomed_description = src.snomed_description
        WHEN NOT MATCHED THEN
            INSERT (clave_negocio, encounter_class, snomed_code, snomed_description)
            VALUES (src.clave_negocio, src.encounter_class, src.snomed_code, src.snomed_description);

        ;WITH proc_dist AS (
            SELECT DISTINCT snomed_code, snomed_description
            FROM silver.procedures
        )
        MERGE gold.Dim_Procedimiento AS tgt
        USING proc_dist AS src
           ON tgt.snomed_code = src.snomed_code
        WHEN MATCHED THEN
            UPDATE SET tgt.snomed_description = src.snomed_description
        WHEN NOT MATCHED THEN
            INSERT (snomed_code, snomed_description)
            VALUES (src.snomed_code, src.snomed_description);

        -- ====================================================================
        -- 4. DIMENSIÓN PACIENTE (SCD TIPO 2)
        -- ====================================================================
        IF OBJECT_ID('tempdb..#pat_oro_src') IS NOT NULL DROP TABLE #pat_oro_src;
        SELECT
            patient_id,
            patient_code,
            birth_date,
            death_date,
            is_deceased,
            marital_status,
            race,
            ethnicity,
            gender,
            city,
            [state],
            county,
            zip_code,
            CASE
                WHEN DATEDIFF(YEAR, birth_date, ISNULL(death_date, @fecha_corte)) < 18 THEN '0-17'
                WHEN DATEDIFF(YEAR, birth_date, ISNULL(death_date, @fecha_corte)) <= 35 THEN '18-35'
                WHEN DATEDIFF(YEAR, birth_date, ISNULL(death_date, @fecha_corte)) <= 59 THEN '36-59'
                ELSE '60+'
            END AS grupo_etario
        INTO #pat_oro_src
        FROM silver.patients;

        -- 4a. Expirar registros vigentes cuyo estado civil, residencia, grupo etario o defunción cambió
        UPDATE tgt
        SET tgt.es_vigente = 0,
            tgt.fecha_fin_vigencia = CAST(SYSUTCDATETIME() AS DATE)
        FROM gold.Dim_Paciente tgt
        INNER JOIN #pat_oro_src src ON tgt.patient_id = src.patient_id
        WHERE tgt.es_vigente = 1
          AND (
              tgt.marital_status <> src.marital_status OR
              tgt.city           <> src.city OR
              tgt.zip_code       <> src.zip_code OR
              tgt.is_deceased    <> src.is_deceased OR
              tgt.grupo_etario   <> src.grupo_etario
          );

        -- 4b. Insertar pacientes nuevos o nuevas versiones SCD2
        INSERT INTO gold.Dim_Paciente (
            patient_id, patient_code, birth_date, death_date, is_deceased,
            marital_status, race, ethnicity, gender, city, [state], county, zip_code,
            grupo_etario, fecha_inicio_vigencia, fecha_fin_vigencia, es_vigente
        )
        SELECT
            src.patient_id, src.patient_code, src.birth_date, src.death_date, src.is_deceased,
            src.marital_status, src.race, src.ethnicity, src.gender, src.city, src.[state], src.county, src.zip_code,
            src.grupo_etario, '2011-01-01', NULL, 1
        FROM #pat_oro_src src
        WHERE NOT EXISTS (
            SELECT 1 FROM gold.Dim_Paciente tgt
            WHERE tgt.patient_id = src.patient_id AND tgt.es_vigente = 1
        );

        -- ====================================================================
        -- 5. TABLA DE HECHOS 1: FACT_ATENCIONES (Idempotente)
        -- ====================================================================
        INSERT INTO gold.Fact_Atenciones (
            encounter_id, fecha_sk, paciente_sk, aseguradora_sk, tipo_atencion_sk, organizacion_sk,
            duracion_minutos, costo_base, costo_total_reclamo, cobertura_aseguradora,
            saldo_no_cubierto, porcentaje_cobertura, tiene_riesgo_financiero,
            reason_code, reason_description
        )
        SELECT
            e.encounter_id,
            ISNULL(df.fecha_sk, -1),
            ISNULL(dp.paciente_sk, -1),
            ISNULL(da.aseguradora_sk, -1),
            ISNULL(dt.tipo_atencion_sk, -1),
            ISNULL(do.organizacion_sk, -1),
            e.duration_minutes,
            e.base_encounter_cost,
            e.total_claim_cost,
            e.payer_coverage,
            e.uncovered_cost,
            e.coverage_pct,
            CASE WHEN e.coverage_pct < 50.00 THEN 1 ELSE 0 END,
            e.reason_code,
            e.reason_description
        FROM silver.encounters e
        LEFT JOIN gold.Dim_Fecha df ON e.encounter_date = df.fecha
        LEFT JOIN gold.Dim_Paciente dp ON e.patient_id = dp.patient_id AND dp.es_vigente = 1
        LEFT JOIN gold.Dim_Aseguradora da ON e.payer_id = da.payer_id
        LEFT JOIN gold.Dim_Tipo_Atencion dt ON CONCAT(e.encounter_class, '|', e.snomed_code) = dt.clave_negocio
        LEFT JOIN gold.Dim_Organizacion do ON e.organization_id = do.organization_id
        WHERE NOT EXISTS (
            SELECT 1 FROM gold.Fact_Atenciones fa WHERE fa.encounter_id = e.encounter_id
        ) OPTION (MAX_GRANT_PERCENT = 10, MAXDOP 1);
        SET @nuevas_at = @@ROWCOUNT;

        SELECT @leidas = COUNT(*), @sum_orig = ISNULL(SUM(total_claim_cost), 0) FROM silver.encounters;
        SELECT @cargadas = COUNT(*), @sum_dest = ISNULL(SUM(costo_total_reclamo), 0) FROM gold.Fact_Atenciones;
        INSERT INTO control.cifras_control (id_ejecucion, capa_origen, capa_destino, entidad, filas_leidas, filas_rechazadas, filas_cargadas, suma_origen, suma_destino)
        VALUES (@id_ejecucion, 'SILVER', 'GOLD', 'gold.Fact_Atenciones', @leidas, 0, @cargadas, @sum_orig, @sum_dest);

        -- ====================================================================
        -- 6. TABLA DE HECHOS 2: FACT_PROCEDIMIENTOS (Idempotente)
        -- ====================================================================
        INSERT INTO gold.Fact_Procedimientos (
            procedure_natural_key, fecha_sk, paciente_sk, procedimiento_sk, aseguradora_sk, organizacion_sk,
            duracion_minutos, costo_base
        )
        SELECT
            CONCAT(CAST(p.encounter_id AS VARCHAR(36)), '|', CONVERT(VARCHAR(19), p.start_ts, 120), '|', p.snomed_code),
            ISNULL(df.fecha_sk, -1),
            ISNULL(dp.paciente_sk, -1),
            ISNULL(dpr.procedimiento_sk, -1),
            ISNULL(da.aseguradora_sk, -1),
            ISNULL(do.organizacion_sk, -1),
            p.duration_minutes,
            p.base_cost
        FROM silver.procedures p
        INNER JOIN silver.encounters e ON p.encounter_id = e.encounter_id
        LEFT JOIN gold.Dim_Fecha df ON p.procedure_date = df.fecha
        LEFT JOIN gold.Dim_Paciente dp ON p.patient_id = dp.patient_id AND dp.es_vigente = 1
        LEFT JOIN gold.Dim_Procedimiento dpr ON p.snomed_code = dpr.snomed_code
        LEFT JOIN gold.Dim_Aseguradora da ON e.payer_id = da.payer_id
        LEFT JOIN gold.Dim_Organizacion do ON e.organization_id = do.organization_id
        WHERE NOT EXISTS (
            SELECT 1 FROM gold.Fact_Procedimientos fp
            WHERE fp.procedure_natural_key = CONCAT(CAST(p.encounter_id AS VARCHAR(36)), '|', CONVERT(VARCHAR(19), p.start_ts, 120), '|', p.snomed_code)
        ) OPTION (MAX_GRANT_PERCENT = 10, MAXDOP 1);
        SET @nuevas_pr = @@ROWCOUNT;

        SELECT @leidas = COUNT(*), @sum_orig = ISNULL(SUM(base_cost), 0) FROM silver.procedures;
        SELECT @cargadas = COUNT(*), @sum_dest = ISNULL(SUM(costo_base), 0) FROM gold.Fact_Procedimientos;
        INSERT INTO control.cifras_control (id_ejecucion, capa_origen, capa_destino, entidad, filas_leidas, filas_rechazadas, filas_cargadas, suma_origen, suma_destino)
        VALUES (@id_ejecucion, 'SILVER', 'GOLD', 'gold.Fact_Procedimientos', @leidas, 0, @cargadas, @sum_orig, @sum_dest);

        UPDATE control.bitacora_etl
        SET fecha_fin = SYSUTCDATETIME(),
            estado = 'COMPLETADO',
            mensaje = CONCAT(N'Capa Oro cargada idempotente. Nuevas atenciones=', @nuevas_at, N'; nuevos procedimientos=', @nuevas_pr)
        WHERE id_ejecucion = @id_ejecucion;
    END TRY
    BEGIN CATCH
        UPDATE control.bitacora_etl
        SET fecha_fin = SYSUTCDATETIME(),
            estado = 'ERROR',
            mensaje = ERROR_MESSAGE()
        WHERE id_ejecucion = @id_ejecucion;
        THROW;
    END CATCH
END
GO



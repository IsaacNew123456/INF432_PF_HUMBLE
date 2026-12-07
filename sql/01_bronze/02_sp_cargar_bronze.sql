-- ============================================================================
-- INF432 · Proyecto Final · Grupo Humble
-- Script: 02_sp_cargar_bronze.sql
-- Propósito: Procedimiento almacenado para ingestar sin transformaciones las
--            fuentes heterogéneas (CSVs hospitalarios + JSONs de feriados/clima)
--            en la capa Bronce, registrando bitácora y cifras de control.
-- ============================================================================

USE DW_Humble_Final;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

CREATE OR ALTER PROCEDURE bronze.sp_cargar_bronze
    @ruta_raw NVARCHAR(500)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @id_ejecucion INT;
    DECLARE @sql NVARCHAR(MAX);
    DECLARE @base NVARCHAR(500);
    DECLARE @filas INT;
    DECLARE @suma DECIMAL(18,2);

    SET @base = CASE
        WHEN RIGHT(@ruta_raw, 1) IN ('\', '/') THEN @ruta_raw
        ELSE @ruta_raw + N'\'
    END;

    INSERT INTO control.bitacora_etl (capa, procedimiento, estado, mensaje)
    VALUES ('BRONZE', 'bronze.sp_cargar_bronze', 'INICIADO', N'Inicio de carga cruda desde ' + @base);
    SET @id_ejecucion = SCOPE_IDENTITY();

    BEGIN TRY
        -- 1. Limpieza de tablas Bronce para recarga idempotente de instantánea cruda
        TRUNCATE TABLE bronze.patients;
        TRUNCATE TABLE bronze.payers;
        TRUNCATE TABLE bronze.organizations;
        TRUNCATE TABLE bronze.encounters;
        TRUNCATE TABLE bronze.procedures;
        TRUNCATE TABLE bronze.us_holidays;
        TRUNCATE TABLE bronze.boston_weather;

        -- 2. Ingesta de CSVs hospitalarios (sin cambios respecto al origen)
        SET @sql = N'BULK INSERT bronze.patients FROM ''' + REPLACE(@base + N'patients.csv', '''', '''''') + N'''
            WITH (FIRSTROW = 2, FIELDTERMINATOR = '','', ROWTERMINATOR = ''0x0d0a'', FORMAT = ''CSV'', CODEPAGE = ''65001'', TABLOCK);';
        EXEC sp_executesql @sql;
        SELECT @filas = COUNT(*) FROM bronze.patients;
        INSERT INTO control.cifras_control (id_ejecucion, capa_origen, capa_destino, entidad, filas_leidas, filas_rechazadas, filas_cargadas, suma_origen, suma_destino)
        VALUES (@id_ejecucion, 'FUENTE_CSV', 'BRONZE', 'bronze.patients', @filas, 0, @filas, 0, 0);

        SET @sql = N'
        DECLARE @csv NVARCHAR(MAX);
        SELECT @csv = REPLACE(REPLACE(BulkColumn, NCHAR(65279), N''''), NCHAR(13), N'''')
        FROM OPENROWSET(BULK ''' + REPLACE(@base + N'payers.csv', '''', '''''') + N''', SINGLE_CLOB) AS src;

        ;WITH lineas AS (
            SELECT LTRIM(RTRIM([value])) AS linea
            FROM STRING_SPLIT(@csv, NCHAR(10))
            WHERE LTRIM(RTRIM([value])) <> N''''
              AND LTRIM(RTRIM([value])) NOT LIKE N''Id,%''
        ),
        xml_lineas AS (
            SELECT TRY_CAST(N''<r><c>'' + REPLACE(REPLACE(REPLACE(linea, N''&'', N''&amp;''), N''<'', N''&lt;''), N'','', N''</c><c>'') + N''</c></r>'' AS XML) AS x
            FROM lineas
        )
        INSERT INTO bronze.payers (Id, [NAME], [ADDRESS], CITY, STATE_HEADQUARTERED, ZIP, PHONE)
        SELECT
            NULLIF(x.value(''(/r/c)[1]'', ''NVARCHAR(100)''), N''''),
            NULLIF(x.value(''(/r/c)[2]'', ''NVARCHAR(200)''), N''''),
            NULLIF(x.value(''(/r/c)[3]'', ''NVARCHAR(200)''), N''''),
            NULLIF(x.value(''(/r/c)[4]'', ''NVARCHAR(100)''), N''''),
            NULLIF(x.value(''(/r/c)[5]'', ''NVARCHAR(50)''),  N''''),
            NULLIF(x.value(''(/r/c)[6]'', ''NVARCHAR(50)''),  N''''),
            NULLIF(x.value(''(/r/c)[7]'', ''NVARCHAR(50)''),  N'''')
        FROM xml_lineas;';
        EXEC sp_executesql @sql;
        SELECT @filas = COUNT(*) FROM bronze.payers;
        INSERT INTO control.cifras_control (id_ejecucion, capa_origen, capa_destino, entidad, filas_leidas, filas_rechazadas, filas_cargadas, suma_origen, suma_destino)
        VALUES (@id_ejecucion, 'FUENTE_CSV', 'BRONZE', 'bronze.payers', @filas, 0, @filas, 0, 0);

        SET @sql = N'BULK INSERT bronze.organizations FROM ''' + REPLACE(@base + N'organizations.csv', '''', '''''') + N'''
            WITH (FIRSTROW = 2, FIELDTERMINATOR = '','', ROWTERMINATOR = ''0x0d0a'', CODEPAGE = ''65001'', TABLOCK);';
        EXEC sp_executesql @sql;
        SELECT @filas = COUNT(*) FROM bronze.organizations;
        INSERT INTO control.cifras_control (id_ejecucion, capa_origen, capa_destino, entidad, filas_leidas, filas_rechazadas, filas_cargadas, suma_origen, suma_destino)
        VALUES (@id_ejecucion, 'FUENTE_CSV', 'BRONZE', 'bronze.organizations', @filas, 0, @filas, 0, 0);

        SET @sql = N'BULK INSERT bronze.encounters FROM ''' + REPLACE(@base + N'encounters.csv', '''', '''''') + N'''
            WITH (FIRSTROW = 2, FIELDTERMINATOR = '','', ROWTERMINATOR = ''0x0d0a'', CODEPAGE = ''65001'', TABLOCK);';
        EXEC sp_executesql @sql;
        SELECT @filas = COUNT(*), @suma = ISNULL(SUM(TRY_CAST(TOTAL_CLAIM_COST AS DECIMAL(18,2))), 0) FROM bronze.encounters;
        INSERT INTO control.cifras_control (id_ejecucion, capa_origen, capa_destino, entidad, filas_leidas, filas_rechazadas, filas_cargadas, suma_origen, suma_destino)
        VALUES (@id_ejecucion, 'FUENTE_CSV', 'BRONZE', 'bronze.encounters', @filas, 0, @filas, @suma, @suma);

        SET @sql = N'BULK INSERT bronze.procedures FROM ''' + REPLACE(@base + N'procedures.csv', '''', '''''') + N'''
            WITH (FIRSTROW = 2, FIELDTERMINATOR = '','', ROWTERMINATOR = ''0x0d0a'', CODEPAGE = ''65001'', TABLOCK);';
        EXEC sp_executesql @sql;
        SELECT @filas = COUNT(*), @suma = ISNULL(SUM(TRY_CAST(BASE_COST AS DECIMAL(18,2))), 0) FROM bronze.procedures;
        INSERT INTO control.cifras_control (id_ejecucion, capa_origen, capa_destino, entidad, filas_leidas, filas_rechazadas, filas_cargadas, suma_origen, suma_destino)
        VALUES (@id_ejecucion, 'FUENTE_CSV', 'BRONZE', 'bronze.procedures', @filas, 0, @filas, @suma, @suma);

        -- 3. Ingesta de JSON de feriados EE. UU. (Fuente heterogénea 2A)
        SET @sql = N'
        INSERT INTO bronze.us_holidays ([date], localName, [name], countryCode, [fixed], [global], counties, launchYear, [types])
        SELECT j.[date], j.localName, j.[name], j.countryCode, j.[fixed], j.[global], j.counties, j.launchYear, j.[types]
        FROM OPENROWSET(BULK ''' + REPLACE(@base + N'us_holidays_2011_2022.json', '''', '''''') + N''', SINGLE_CLOB) AS src
        CROSS APPLY OPENJSON(src.BulkColumn)
        WITH (
            [date]      NVARCHAR(50)  ''$.date'',
            localName   NVARCHAR(200) ''$.localName'',
            [name]      NVARCHAR(200) ''$.name'',
            countryCode NVARCHAR(20)  ''$.countryCode'',
            [fixed]     NVARCHAR(20)  ''$.fixed'',
            [global]    NVARCHAR(20)  ''$.global'',
            counties    NVARCHAR(MAX) ''$.counties'' AS JSON,
            launchYear  NVARCHAR(20)  ''$.launchYear'',
            [types]     NVARCHAR(MAX) ''$.types'' AS JSON
        ) AS j;';
        EXEC sp_executesql @sql;
        SELECT @filas = COUNT(*) FROM bronze.us_holidays;
        INSERT INTO control.cifras_control (id_ejecucion, capa_origen, capa_destino, entidad, filas_leidas, filas_rechazadas, filas_cargadas, suma_origen, suma_destino)
        VALUES (@id_ejecucion, 'FUENTE_JSON', 'BRONZE', 'bronze.us_holidays', @filas, 0, @filas, 0, 0);

        -- 4. Ingesta de JSON de clima diario Boston (Fuente heterogénea 2B)
        SET @sql = N'
        DECLARE @doc NVARCHAR(MAX);
        SELECT @doc = BulkColumn
        FROM OPENROWSET(BULK ''' + REPLACE(@base + N'boston_weather_2011_2022.json', '''', '''''') + N''', SINGLE_CLOB) AS src;

        INSERT INTO bronze.boston_weather (weather_date, temperature_2m_mean, precipitation_sum, snowfall_sum)
        SELECT
            t.[value]  AS weather_date,
            tm.[value] AS temperature_2m_mean,
            pr.[value] AS precipitation_sum,
            sn.[value] AS snowfall_sum
        FROM OPENJSON(@doc, ''$.daily.time'') t
        INNER JOIN OPENJSON(@doc, ''$.daily.temperature_2m_mean'') tm ON t.[key] = tm.[key]
        INNER JOIN OPENJSON(@doc, ''$.daily.precipitation_sum'')   pr ON t.[key] = pr.[key]
        INNER JOIN OPENJSON(@doc, ''$.daily.snowfall_sum'')        sn ON t.[key] = sn.[key];';
        EXEC sp_executesql @sql;
        SELECT @filas = COUNT(*) FROM bronze.boston_weather;
        INSERT INTO control.cifras_control (id_ejecucion, capa_origen, capa_destino, entidad, filas_leidas, filas_rechazadas, filas_cargadas, suma_origen, suma_destino)
        VALUES (@id_ejecucion, 'FUENTE_JSON', 'BRONZE', 'bronze.boston_weather', @filas, 0, @filas, 0, 0);

        UPDATE control.bitacora_etl
        SET fecha_fin = SYSUTCDATETIME(),
            estado = 'COMPLETADO',
            mensaje = N'Capa Bronce cargada exitosamente (7 tablas).'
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

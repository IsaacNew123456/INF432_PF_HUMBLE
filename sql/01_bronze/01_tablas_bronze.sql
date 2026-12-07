-- ============================================================================
-- INF432 · Proyecto Final · Grupo Humble
-- Script: 01_tablas_bronze.sql
-- Propósito: Tablas crudas de la capa Bronce. Almacenan las fuentes origen
--            tal cual llegan (texto crudo), sin limpieza ni transformaciones.
-- ============================================================================

USE DW_Humble_Final;
GO

IF OBJECT_ID(N'bronze.patients', N'U') IS NULL
BEGIN
    CREATE TABLE bronze.patients (
        Id          NVARCHAR(100) NULL,
        BIRTHDATE   NVARCHAR(100) NULL,
        DEATHDATE   NVARCHAR(100) NULL,
        MARITAL     NVARCHAR(50)  NULL,
        RACE        NVARCHAR(50)  NULL,
        ETHNICITY   NVARCHAR(50)  NULL,
        GENDER      NVARCHAR(50)  NULL,
        CITY        NVARCHAR(100) NULL,
        [STATE]     NVARCHAR(100) NULL,
        COUNTY      NVARCHAR(100) NULL,
        ZIP         NVARCHAR(50)  NULL
    );
END
GO

IF OBJECT_ID(N'bronze.payers', N'U') IS NULL
BEGIN
    CREATE TABLE bronze.payers (
        Id                  NVARCHAR(100) NULL,
        [NAME]              NVARCHAR(200) NULL,
        [ADDRESS]           NVARCHAR(200) NULL,
        CITY                NVARCHAR(100) NULL,
        STATE_HEADQUARTERED NVARCHAR(50)  NULL,
        ZIP                 NVARCHAR(50)  NULL,
        PHONE               NVARCHAR(50)  NULL
    );
END
GO

IF OBJECT_ID(N'bronze.organizations', N'U') IS NULL
BEGIN
    CREATE TABLE bronze.organizations (
        Id          NVARCHAR(100) NULL,
        [NAME]      NVARCHAR(200) NULL,
        [ADDRESS]   NVARCHAR(200) NULL,
        CITY        NVARCHAR(100) NULL,
        [STATE]     NVARCHAR(50)  NULL,
        ZIP         NVARCHAR(50)  NULL,
        LAT         NVARCHAR(50)  NULL,
        LON         NVARCHAR(50)  NULL
    );
END
GO

IF OBJECT_ID(N'bronze.encounters', N'U') IS NULL
BEGIN
    CREATE TABLE bronze.encounters (
        Id                  NVARCHAR(100) NULL,
        [START]             NVARCHAR(100) NULL,
        [STOP]              NVARCHAR(100) NULL,
        PATIENT             NVARCHAR(100) NULL,
        ORGANIZATION        NVARCHAR(100) NULL,
        PAYER               NVARCHAR(100) NULL,
        ENCOUNTERCLASS      NVARCHAR(100) NULL,
        CODE                NVARCHAR(100) NULL,
        [DESCRIPTION]       NVARCHAR(500) NULL,
        BASE_ENCOUNTER_COST NVARCHAR(50)  NULL,
        TOTAL_CLAIM_COST    NVARCHAR(50)  NULL,
        PAYER_COVERAGE      NVARCHAR(50)  NULL,
        REASONCODE          NVARCHAR(100) NULL,
        REASONDESCRIPTION   NVARCHAR(500) NULL
    );
END
GO

IF OBJECT_ID(N'bronze.procedures', N'U') IS NULL
BEGIN
    CREATE TABLE bronze.procedures (
        [START]             NVARCHAR(100) NULL,
        [STOP]              NVARCHAR(100) NULL,
        PATIENT             NVARCHAR(100) NULL,
        ENCOUNTER           NVARCHAR(100) NULL,
        CODE                NVARCHAR(100) NULL,
        [DESCRIPTION]       NVARCHAR(500) NULL,
        BASE_COST           NVARCHAR(50)  NULL,
        REASONCODE          NVARCHAR(100) NULL,
        REASONDESCRIPTION   NVARCHAR(500) NULL
    );
END
GO

IF OBJECT_ID(N'bronze.us_holidays', N'U') IS NULL
BEGIN
    CREATE TABLE bronze.us_holidays (
        [date]       NVARCHAR(50)  NULL,
        localName    NVARCHAR(200) NULL,
        [name]       NVARCHAR(200) NULL,
        countryCode  NVARCHAR(20)  NULL,
        [fixed]      NVARCHAR(20)  NULL,
        [global]     NVARCHAR(20)  NULL,
        counties     NVARCHAR(MAX) NULL,
        launchYear   NVARCHAR(20)  NULL,
        [types]      NVARCHAR(200) NULL
    );
END
GO

IF OBJECT_ID(N'bronze.boston_weather', N'U') IS NULL
BEGIN
    CREATE TABLE bronze.boston_weather (
        weather_date        NVARCHAR(50) NULL,
        temperature_2m_mean NVARCHAR(50) NULL,
        precipitation_sum   NVARCHAR(50) NULL,
        snowfall_sum        NVARCHAR(50) NULL
    );
END
GO

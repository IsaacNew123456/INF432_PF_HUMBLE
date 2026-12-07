-- ============================================================================
-- INF432 · Proyecto Final · Grupo Humble
-- Script: 01_tablas_silver.sql
-- Propósito: Tablas limpias, tipadas, estandarizadas y sin PII de la capa Plata.
-- ============================================================================

USE DW_Humble_Final;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'silver.patients', N'U') IS NULL
BEGIN
    CREATE TABLE silver.patients (
        patient_id      UNIQUEIDENTIFIER NOT NULL PRIMARY KEY,
        patient_code    VARCHAR(20)      NOT NULL UNIQUE,
        birth_date      DATE             NOT NULL,
        death_date      DATE             NULL,
        is_deceased     BIT              NOT NULL,
        marital_status  VARCHAR(20)      NOT NULL,
        race            VARCHAR(30)      NOT NULL,
        ethnicity       VARCHAR(30)      NOT NULL,
        gender          CHAR(1)          NOT NULL,
        city            NVARCHAR(100)    NOT NULL,
        [state]         NVARCHAR(60)     NOT NULL,
        county          NVARCHAR(100)    NOT NULL,
        zip_code        CHAR(5)          NOT NULL
    );
END
GO

IF OBJECT_ID(N'silver.payers', N'U') IS NULL
BEGIN
    CREATE TABLE silver.payers (
        payer_id        UNIQUEIDENTIFIER NOT NULL PRIMARY KEY,
        payer_name      NVARCHAR(150)    NOT NULL,
        city            NVARCHAR(100)    NOT NULL,
        state_hq        VARCHAR(10)      NOT NULL,
        zip_code        CHAR(5)          NOT NULL,
        payer_type      VARCHAR(30)      NOT NULL
    );
END
GO

IF OBJECT_ID(N'silver.organizations', N'U') IS NULL
BEGIN
    CREATE TABLE silver.organizations (
        organization_id UNIQUEIDENTIFIER NOT NULL PRIMARY KEY,
        org_name        NVARCHAR(150)    NOT NULL,
        city            NVARCHAR(100)    NOT NULL,
        [state]         VARCHAR(10)      NOT NULL,
        zip_code        CHAR(5)          NOT NULL
    );
END
GO

IF OBJECT_ID(N'silver.encounters', N'U') IS NULL
BEGIN
    CREATE TABLE silver.encounters (
        encounter_id        UNIQUEIDENTIFIER NOT NULL PRIMARY KEY,
        start_ts            DATETIME2(0)     NOT NULL,
        stop_ts             DATETIME2(0)     NOT NULL,
        encounter_date      DATE             NOT NULL,
        duration_minutes    INT              NOT NULL,
        patient_id          UNIQUEIDENTIFIER NOT NULL,
        organization_id     UNIQUEIDENTIFIER NOT NULL,
        payer_id            UNIQUEIDENTIFIER NOT NULL,
        encounter_class     VARCHAR(30)      NOT NULL,
        snomed_code         VARCHAR(30)      NOT NULL,
        snomed_description  NVARCHAR(255)    NOT NULL,
        base_encounter_cost DECIMAL(12,2)    NOT NULL,
        total_claim_cost    DECIMAL(12,2)    NOT NULL,
        payer_coverage      DECIMAL(12,2)    NOT NULL,
        uncovered_cost      DECIMAL(12,2)    NOT NULL,
        coverage_pct        DECIMAL(7,4)     NOT NULL,
        reason_code         VARCHAR(30)      NOT NULL,
        reason_description  NVARCHAR(255)    NOT NULL
    );
END
GO

IF OBJECT_ID(N'silver.procedures', N'U') IS NULL
BEGIN
    CREATE TABLE silver.procedures (
        procedure_src_id    BIGINT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        encounter_id        UNIQUEIDENTIFIER NOT NULL,
        patient_id          UNIQUEIDENTIFIER NOT NULL,
        start_ts            DATETIME2(0)     NOT NULL,
        stop_ts             DATETIME2(0)     NOT NULL,
        procedure_date      DATE             NOT NULL,
        duration_minutes    INT              NOT NULL,
        snomed_code         VARCHAR(30)      NOT NULL,
        snomed_description  NVARCHAR(255)    NOT NULL,
        base_cost           DECIMAL(12,2)    NOT NULL,
        reason_code         VARCHAR(30)      NOT NULL,
        reason_description  NVARCHAR(255)    NOT NULL,
        CONSTRAINT UQ_silver_procedures UNIQUE (encounter_id, start_ts, snomed_code)
    );
END
GO

IF OBJECT_ID(N'silver.us_holidays', N'U') IS NULL
BEGIN
    CREATE TABLE silver.us_holidays (
        holiday_date    DATE          NOT NULL PRIMARY KEY,
        holiday_name    NVARCHAR(150) NOT NULL,
        local_name      NVARCHAR(150) NOT NULL,
        is_global       BIT           NOT NULL,
        scope           VARCHAR(20)   NOT NULL
    );
END
GO

IF OBJECT_ID(N'silver.boston_weather', N'U') IS NULL
BEGIN
    CREATE TABLE silver.boston_weather (
        weather_date      DATE         NOT NULL PRIMARY KEY,
        temp_mean_c       DECIMAL(5,2) NOT NULL,
        precip_mm         DECIMAL(6,2) NOT NULL,
        snow_cm           DECIMAL(6,2) NOT NULL,
        weather_condition VARCHAR(20)  NOT NULL
    );
END
GO

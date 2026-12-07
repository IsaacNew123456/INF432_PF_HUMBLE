-- ============================================================================
-- INF432 · Proyecto Final · Grupo Humble
-- Script: 01_tablas_gold.sql
-- Propósito: Modelo estrella de la capa Oro (6 dimensiones, 2 tablas de hechos,
--            miembro desconocido -1, SCD Tipo 1 y Tipo 2, y tablas de minería).
-- ============================================================================

USE DW_Humble_Final;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- ============================================================================
-- DIMENSIONES
-- ============================================================================

-- 1. Dimensión Fecha (generada continuamente + enriquecida con Fuente 2 JSON)
IF OBJECT_ID(N'gold.Dim_Fecha', N'U') IS NULL
BEGIN
    CREATE TABLE gold.Dim_Fecha (
        fecha_sk            INT           NOT NULL PRIMARY KEY, -- YYYYMMDD o -1
        fecha               DATE          NOT NULL,
        anio                SMALLINT      NOT NULL,
        trimestre           TINYINT       NOT NULL,
        mes                 TINYINT       NOT NULL,
        nombre_mes          VARCHAR(20)   NOT NULL,
        anio_mes            CHAR(7)       NOT NULL,
        dia_mes             TINYINT       NOT NULL,
        dia_semana          TINYINT       NOT NULL,
        nombre_dia          VARCHAR(20)   NOT NULL,
        es_fin_de_semana    BIT           NOT NULL,
        es_feriado          BIT           NOT NULL,
        nombre_feriado      NVARCHAR(150) NOT NULL,
        temp_mean_c         DECIMAL(5,2)  NULL,
        precip_mm           DECIMAL(6,2)  NULL,
        snow_cm             DECIMAL(6,2)  NULL,
        condicion_climatica VARCHAR(20)   NOT NULL
    );
END
GO

-- 2. Dimensión Paciente (SCD Tipo 2 + sin PII)
IF OBJECT_ID(N'gold.Dim_Paciente', N'U') IS NULL
BEGIN
    CREATE TABLE gold.Dim_Paciente (
        paciente_sk           INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        patient_id            UNIQUEIDENTIFIER  NOT NULL,
        patient_code          VARCHAR(20)       NOT NULL,
        birth_date            DATE              NOT NULL,
        death_date            DATE              NULL,
        is_deceased           BIT               NOT NULL,
        marital_status        VARCHAR(20)       NOT NULL,
        race                  VARCHAR(30)       NOT NULL,
        ethnicity             VARCHAR(30)       NOT NULL,
        gender                CHAR(1)           NOT NULL,
        city                  NVARCHAR(100)     NOT NULL,
        [state]               NVARCHAR(60)      NOT NULL,
        county                NVARCHAR(100)     NOT NULL,
        zip_code              CHAR(5)           NOT NULL,
        grupo_etario          VARCHAR(15)       NOT NULL,
        fecha_inicio_vigencia DATE              NOT NULL,
        fecha_fin_vigencia    DATE              NULL,
        es_vigente            BIT               NOT NULL
    );
END
GO

-- 3. Dimensión Aseguradora (SCD Tipo 1)
IF OBJECT_ID(N'gold.Dim_Aseguradora', N'U') IS NULL
BEGIN
    CREATE TABLE gold.Dim_Aseguradora (
        aseguradora_sk INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        payer_id       UNIQUEIDENTIFIER  NOT NULL UNIQUE,
        payer_name     NVARCHAR(150)     NOT NULL,
        payer_type     VARCHAR(30)       NOT NULL,
        city           NVARCHAR(100)     NOT NULL,
        state_hq       VARCHAR(10)       NOT NULL,
        zip_code       CHAR(5)           NOT NULL
    );
END
GO

-- 4. Dimensión Tipo de Atención (SCD Tipo 1)
IF OBJECT_ID(N'gold.Dim_Tipo_Atencion', N'U') IS NULL
BEGIN
    CREATE TABLE gold.Dim_Tipo_Atencion (
        tipo_atencion_sk   INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        clave_negocio      VARCHAR(70)       NOT NULL UNIQUE,
        encounter_class    VARCHAR(30)       NOT NULL,
        snomed_code        VARCHAR(30)       NOT NULL,
        snomed_description NVARCHAR(255)     NOT NULL
    );
END
GO

-- 5. Dimensión Procedimiento (SCD Tipo 1)
IF OBJECT_ID(N'gold.Dim_Procedimiento', N'U') IS NULL
BEGIN
    CREATE TABLE gold.Dim_Procedimiento (
        procedimiento_sk   INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        snomed_code        VARCHAR(30)       NOT NULL UNIQUE,
        snomed_description NVARCHAR(255)     NOT NULL
    );
END
GO

-- 6. Dimensión Organización (SCD Tipo 1)
IF OBJECT_ID(N'gold.Dim_Organizacion', N'U') IS NULL
BEGIN
    CREATE TABLE gold.Dim_Organizacion (
        organizacion_sk INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        organization_id UNIQUEIDENTIFIER  NOT NULL UNIQUE,
        org_name        NVARCHAR(150)     NOT NULL,
        city            NVARCHAR(100)     NOT NULL,
        [state]         VARCHAR(10)       NOT NULL,
        zip_code        CHAR(5)           NOT NULL
    );
END
GO

-- ============================================================================
-- TABLAS DE HECHOS
-- ============================================================================

-- Grano: 1 fila por atención médica registrada (encounter_id)
IF OBJECT_ID(N'gold.Fact_Atenciones', N'U') IS NULL
BEGIN
    CREATE TABLE gold.Fact_Atenciones (
        atencion_sk             BIGINT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        encounter_id            UNIQUEIDENTIFIER     NOT NULL UNIQUE,
        fecha_sk                INT                  NOT NULL REFERENCES gold.Dim_Fecha(fecha_sk),
        paciente_sk             INT                  NOT NULL REFERENCES gold.Dim_Paciente(paciente_sk),
        aseguradora_sk          INT                  NOT NULL REFERENCES gold.Dim_Aseguradora(aseguradora_sk),
        tipo_atencion_sk        INT                  NOT NULL REFERENCES gold.Dim_Tipo_Atencion(tipo_atencion_sk),
        organizacion_sk         INT                  NOT NULL REFERENCES gold.Dim_Organizacion(organizacion_sk),
        duracion_minutos        INT                  NOT NULL,
        costo_base              DECIMAL(12,2)        NOT NULL,
        costo_total_reclamo     DECIMAL(12,2)        NOT NULL,
        cobertura_aseguradora   DECIMAL(12,2)        NOT NULL,
        saldo_no_cubierto       DECIMAL(12,2)        NOT NULL,
        porcentaje_cobertura    DECIMAL(7,4)         NOT NULL,
        tiene_riesgo_financiero BIT                  NOT NULL,
        reason_code             VARCHAR(30)          NOT NULL,
        reason_description      NVARCHAR(255)        NOT NULL
    );
END
GO

-- Grano: 1 fila por procedimiento clínico realizado dentro de una atención
IF OBJECT_ID(N'gold.Fact_Procedimientos', N'U') IS NULL
BEGIN
    CREATE TABLE gold.Fact_Procedimientos (
        procedimiento_hecho_sk BIGINT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        procedure_natural_key  VARCHAR(120)         NOT NULL UNIQUE,
        fecha_sk               INT                  NOT NULL REFERENCES gold.Dim_Fecha(fecha_sk),
        paciente_sk            INT                  NOT NULL REFERENCES gold.Dim_Paciente(paciente_sk),
        procedimiento_sk       INT                  NOT NULL REFERENCES gold.Dim_Procedimiento(procedimiento_sk),
        aseguradora_sk         INT                  NOT NULL REFERENCES gold.Dim_Aseguradora(aseguradora_sk),
        organizacion_sk        INT                  NOT NULL REFERENCES gold.Dim_Organizacion(organizacion_sk),
        duracion_minutos       INT                  NOT NULL,
        costo_base             DECIMAL(12,2)        NOT NULL
    );
END
GO

-- ============================================================================
-- TABLAS DE RESULTADOS DE MINERÍA EN CAPA ORO
-- ============================================================================

IF OBJECT_ID(N'gold.Mineria_Pronosticos', N'U') IS NULL
BEGIN
    CREATE TABLE gold.Mineria_Pronosticos (
        id_pronostico      INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        fecha_sk           INT               NOT NULL REFERENCES gold.Dim_Fecha(fecha_sk),
        anio_mes           CHAR(7)           NOT NULL,
        modelo             VARCHAR(30)       NOT NULL,
        tipo_periodo       VARCHAR(20)       NOT NULL, -- 'Prueba' o 'Futuro'
        valor_real         DECIMAL(12,2)     NULL,
        valor_predicho     DECIMAL(12,2)     NOT NULL,
        limite_inferior_95 DECIMAL(12,2)     NULL,
        limite_superior_95 DECIMAL(12,2)     NULL,
        rmse_prueba        DECIMAL(12,4)     NULL,
        mape_prueba        DECIMAL(10,4)     NULL,
        es_modelo_ganador  BIT               NOT NULL DEFAULT 0,
        fecha_ejecucion    DATETIME2(0)      NOT NULL DEFAULT SYSUTCDATETIME()
    );
END
GO

IF OBJECT_ID(N'gold.Mineria_Segmentacion_Pacientes', N'U') IS NULL
BEGIN
    CREATE TABLE gold.Mineria_Segmentacion_Pacientes (
        paciente_sk               INT           NOT NULL PRIMARY KEY REFERENCES gold.Dim_Paciente(paciente_sk),
        total_atenciones          INT           NOT NULL,
        atenciones_emergencia     INT           NOT NULL,
        costo_total_acumulado     DECIMAL(14,2) NOT NULL,
        cobertura_promedio_pct    DECIMAL(7,4)  NOT NULL,
        diversidad_procedimientos INT           NOT NULL,
        cluster_id                INT           NOT NULL,
        nombre_segmento           NVARCHAR(60)  NOT NULL,
        prioridad_clinica         VARCHAR(20)   NOT NULL,
        silhouette_score          DECIMAL(6,4)  NOT NULL,
        fecha_ejecucion           DATETIME2(0)  NOT NULL DEFAULT SYSUTCDATETIME()
    );
END
GO

IF OBJECT_ID(N'gold.Mineria_Riesgo_Financiero', N'U') IS NULL
BEGIN
    CREATE TABLE gold.Mineria_Riesgo_Financiero (
        atencion_sk         BIGINT       NOT NULL PRIMARY KEY REFERENCES gold.Fact_Atenciones(atencion_sk),
        conjunto            VARCHAR(15)  NOT NULL, -- 'Entrenamiento' / 'Prueba'
        clase_real          BIT          NOT NULL,
        clase_predicha      BIT          NOT NULL,
        probabilidad_riesgo DECIMAL(6,4) NOT NULL,
        nivel_alerta        VARCHAR(20)  NOT NULL,
        accuracy_modelo     DECIMAL(6,4) NOT NULL,
        f1_modelo           DECIMAL(6,4) NOT NULL,
        fecha_ejecucion     DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()
    );
END
GO

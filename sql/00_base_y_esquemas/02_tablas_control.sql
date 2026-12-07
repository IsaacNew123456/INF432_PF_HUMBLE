-- ============================================================================
-- INF432 · Proyecto Final · Grupo Humble
-- Script: 02_tablas_control.sql
-- Propósito: Tablas de bitácora ETL, cifras de control entre capas y registro
--            de filas rechazadas por reglas de calidad en la capa Plata.
-- ============================================================================

USE DW_Humble_Final;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

IF OBJECT_ID(N'control.bitacora_etl', N'U') IS NULL
BEGIN
    CREATE TABLE control.bitacora_etl (
        id_ejecucion    INT IDENTITY(1,1) PRIMARY KEY,
        fecha_inicio    DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME(),
        fecha_fin       DATETIME2(0) NULL,
        capa            VARCHAR(20) NOT NULL,
        procedimiento   NVARCHAR(120) NOT NULL,
        estado          VARCHAR(20) NOT NULL,
        mensaje         NVARCHAR(500) NULL
    );
END
GO

IF OBJECT_ID(N'control.cifras_control', N'U') IS NULL
BEGIN
    CREATE TABLE control.cifras_control (
        id_control       INT IDENTITY(1,1) PRIMARY KEY,
        id_ejecucion     INT NOT NULL REFERENCES control.bitacora_etl(id_ejecucion),
        capa_origen      VARCHAR(20) NOT NULL,
        capa_destino     VARCHAR(20) NOT NULL,
        entidad          NVARCHAR(100) NOT NULL,
        filas_leidas     INT NOT NULL,
        filas_rechazadas INT NOT NULL DEFAULT 0,
        filas_cargadas   INT NOT NULL,
        suma_origen      DECIMAL(18,2) NOT NULL DEFAULT 0.00,
        suma_destino     DECIMAL(18,2) NOT NULL DEFAULT 0.00,
        diferencia       AS (suma_origen - suma_destino) PERSISTED,
        fecha_registro   DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()
    );
END
GO

IF OBJECT_ID(N'control.plata_rechazos', N'U') IS NULL
BEGIN
    CREATE TABLE control.plata_rechazos (
        id_rechazo       INT IDENTITY(1,1) PRIMARY KEY,
        id_ejecucion     INT NOT NULL REFERENCES control.bitacora_etl(id_ejecucion),
        tabla_origen     NVARCHAR(100) NOT NULL,
        clave_natural    NVARCHAR(150) NULL,
        motivo_rechazo   NVARCHAR(250) NOT NULL,
        detalle_registro NVARCHAR(1000) NULL,
        fecha_registro   DATETIME2(0) NOT NULL DEFAULT SYSUTCDATETIME()
    );
END
GO

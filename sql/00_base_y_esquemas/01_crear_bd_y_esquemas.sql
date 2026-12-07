-- ============================================================================
-- INF432 · Proyecto Final · Grupo Humble
-- Script: 01_crear_bd_y_esquemas.sql
-- Propósito: Crear la base de datos DW_Humble_Final y los esquemas por capas
--            (bronze, silver, gold, control) de forma idempotente.
-- ============================================================================

USE master;
GO

IF DB_ID(N'DW_Humble_Final') IS NULL
BEGIN
    CREATE DATABASE DW_Humble_Final;
END
GO

USE DW_Humble_Final;
GO

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'control')
    EXEC(N'CREATE SCHEMA control');
GO

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'bronze')
    EXEC(N'CREATE SCHEMA bronze');
GO

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'silver')
    EXEC(N'CREATE SCHEMA silver');
GO

IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = N'gold')
    EXEC(N'CREATE SCHEMA gold');
GO

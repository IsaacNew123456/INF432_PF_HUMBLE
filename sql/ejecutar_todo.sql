-- ============================================================================
-- INF432 · Proyecto Final · Grupo Humble
-- Script maestro: ejecutar_todo.sql
-- Propósito: Reconstruir desde una base vacía toda la estructura (control,
--            bronze, silver, gold) y ejecutar la carga completa de las 3 capas.
-- Ejecución recomendada desde la raíz del repositorio INF432_PF_Humble:
--   sqlcmd -S localhost -E -I -f 65001 -b -i sql\ejecutar_todo.sql
-- ============================================================================

:on error exit

-- Ruta por defecto (ajustar con -v RutaRaw="..." si se ejecuta desde otra ubicación)

PRINT '=== 1. Creando base de datos, esquemas y tablas de control ===';
:r sql\00_base_y_esquemas\01_crear_bd_y_esquemas.sql
:r sql\00_base_y_esquemas\02_tablas_control.sql

PRINT '=== 2. Creando tablas y SP de capa Bronce ===';
:r sql\01_bronze\01_tablas_bronze.sql
:r sql\01_bronze\02_sp_cargar_bronze.sql

PRINT '=== 3. Creando tablas y SP de capa Plata ===';
:r sql\02_silver\01_tablas_silver.sql
:r sql\02_silver\02_sp_cargar_silver.sql

PRINT '=== 4. Creando modelo estrella, SP, índices y vistas de capa Oro ===';
:r sql\03_gold\01_tablas_gold.sql
:r sql\03_gold\02_sp_cargar_gold.sql
:r sql\03_gold\03_indices_y_vistas_gold.sql

PRINT '=== 5. Ejecutando flujo ETL completo: Bronce -> Plata -> Oro ===';
USE DW_Humble_Final;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

EXEC bronze.sp_cargar_bronze @ruta_raw = N'$(RutaRaw)';
EXEC silver.sp_cargar_silver;
EXEC gold.sp_cargar_gold;
GO

PRINT '=== 6. Resumen de cifras de control de la última ejecución ===';
SELECT
    b.capa,
    c.entidad,
    c.filas_leidas,
    c.filas_rechazadas,
    c.filas_cargadas,
    c.suma_origen,
    c.suma_destino,
    c.diferencia
FROM control.cifras_control c
INNER JOIN control.bitacora_etl b ON c.id_ejecucion = b.id_ejecucion
WHERE c.id_ejecucion >= (SELECT MAX(id_ejecucion) - 2 FROM control.bitacora_etl)
ORDER BY c.id_control;
GO

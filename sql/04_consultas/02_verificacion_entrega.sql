USE DW_Humble_Final;
GO
SET NOCOUNT ON;

SELECT id_ejecucion, capa, estado, fecha_inicio, fecha_fin, mensaje
FROM control.bitacora_etl
ORDER BY id_ejecucion;

SELECT b.id_ejecucion, b.estado, c.entidad, c.filas_leidas,
       c.filas_rechazadas, c.filas_cargadas, c.suma_origen, c.suma_destino, c.diferencia
FROM control.bitacora_etl AS b
JOIN control.cifras_control AS c ON c.id_ejecucion = b.id_ejecucion
ORDER BY b.id_ejecucion, c.entidad;

SELECT
    (SELECT COUNT_BIG(*) FROM gold.Fact_Atenciones) AS atenciones,
    (SELECT COUNT_BIG(*) FROM gold.Fact_Procedimientos) AS procedimientos,
    (SELECT COUNT_BIG(*) FROM gold.vw_serie_mensual_atenciones) AS periodos_mensuales,
    (SELECT COUNT_BIG(*) FROM gold.Mineria_Pronosticos) AS pronosticos,
    (SELECT COUNT_BIG(*) FROM gold.Mineria_Segmentacion_Pacientes) AS pacientes_segmentados,
    (SELECT COUNT_BIG(*) FROM gold.Mineria_Riesgo_Financiero) AS predicciones_riesgo;

IF (SELECT COUNT_BIG(*) FROM gold.Fact_Atenciones) < 5000
    THROW 51001, 'Volumen insuficiente de atenciones en Oro.', 1;

IF (SELECT COUNT_BIG(*) FROM gold.vw_serie_mensual_atenciones) < 36
    THROW 51002, 'La serie no tiene el minimo de 36 periodos.', 1;
GO

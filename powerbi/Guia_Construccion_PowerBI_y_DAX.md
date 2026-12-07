# Guía de Construcción en Power BI Desktop (`INF432_PF_Humble_Informes.pbix`)

> **Regla crítica de la rúbrica (Criterio 6):** Power BI debe conectarse **únicamente al esquema `gold`** de SQL Server (`DW_Humble_Final`), replicando el esquema estrella, con **mínimo 5 páginas**, cada una indicando explícitamente **qué decisión apoya (D1, D2 o D3)**.

---

## 1. Conexión y Modelo Estrella (Modo: Importar)
1. Abrir **Power BI Desktop** → **Obtener datos** → **SQL Server**.
2. Servidor: `.\SQLEXPRESS` · Base de datos: `DW_Humble_Final` · Modo: **Importar**.
3. Seleccionar **únicamente** las siguientes tablas del esquema `gold`:
   * **Hechos:** `gold.Fact_Atenciones`, `gold.Fact_Procedimientos`
   * **Dimensiones:** `gold.Dim_Fecha`, `gold.Dim_Paciente`, `gold.Dim_Aseguradora`, `gold.Dim_Tipo_Atencion`, `gold.Dim_Procedimiento`, `gold.Dim_Organizacion`
   * **Minería (en Oro):** `gold.Mineria_Pronosticos`, `gold.Mineria_Segmentacion_Pacientes`, `gold.Mineria_Riesgo_Financiero`
4. En **Vista de Modelo**, verificar relaciones `1 : N` (dirección de filtro único de Dimensión → Hecho):
   * `Dim_Fecha[fecha_sk]` → `Fact_Atenciones[fecha_sk]`, `Fact_Procedimientos[fecha_sk]`, `Mineria_Pronosticos[fecha_sk]`
   * `Dim_Paciente[paciente_sk]` → `Fact_Atenciones[paciente_sk]`, `Fact_Procedimientos[paciente_sk]`, `Mineria_Segmentacion_Pacientes[paciente_sk]` (verificar unicidad en ambos extremos)
   * `Dim_Aseguradora[aseguradora_sk]` → `Fact_Atenciones[aseguradora_sk]`, `Fact_Procedimientos[aseguradora_sk]`
   * `Dim_Tipo_Atencion[tipo_atencion_sk]` → `Fact_Atenciones[tipo_atencion_sk]`
   * `Dim_Procedimiento[procedimiento_sk]` → `Fact_Procedimientos[procedimiento_sk]`
   * `Dim_Organizacion[organizacion_sk]` → `Fact_Atenciones[organizacion_sk]`, `Fact_Procedimientos[organizacion_sk]`
   * `Fact_Atenciones[atencion_sk]` ↔ `Mineria_Riesgo_Financiero[atencion_sk]` (verificar unicidad en ambos extremos)
5. Marcar `gold Dim_Fecha` como **Tabla de fechas** usando la columna `fecha` y filtrar visualmente `fecha_sk <> -1` en páginas analíticas.
6. Crear una tabla vacía para medidas llamada `_Medidas` (*Especificar datos*) y pegar las fórmulas de [Medidas_DAX.dax](Medidas_DAX.dax).

---

## 2. Diseño de las 5 Páginas Obligatorias

| Página | Título sugerido en encabezado | Decisión que apoya | Visuales clave |
| :--- | :--- | :--- | :--- |
| **1. Resumen Gerencial** | *Tablero Ejecutivo · Control Clínico y Financiero* | **D1, D2 y D3** | Tarjetas KPI (`Total Atenciones`, `Costo Total Reclamos`, `Saldo No Cubierto`, `Tasa Riesgo Financiero (%)`), serie anual de atenciones vs. costo, y tabla resumen por clase de atención. |
| **2. Demanda Temporal y Clima** | *Dinámica Temporal, Feriados y Demanda Clínica* | **D1** (Capacidad) | Línea mensual `Total Atenciones` + `Media Móvil 3M Atenciones`, matriz `Año × Trimestre`, comparativa `es_feriado` vs. día normal y `condicion_climatica` (Nieve/Lluvia/Despejado), segmentadores por Año y Clase. |
| **3. Aseguradoras y Procedimientos** | *Convenios, Coberturas y Pareto de Procedimientos* | **D3** (Convenios) | Barras horizontales `Tasa Riesgo Financiero (%)` por `payer_name` y `payer_type`, dispersión `Costo Total` vs. `Porcentaje Cobertura Ponderado`, Top 10 procedimientos (`Dim_Procedimiento`) por costo acumulado. |
| **4. Pronóstico (Prophet vs. ARIMA)** | *Proyección de Demanda 2022 · Prophet vs. ARIMA* | **D1** (Capacidad) | Gráfico de líneas comparando `valor_real`, `Pronóstico Prophet`, `Pronóstico ARIMA` y banda `Límite Inferior IC95`–`Límite Superior IC95`; tarjetas con `MAPE` y `RMSE` de prueba; tabla de proyección mensual `2022-02` a `2023-01`. |
| **5. Segmentos y Riesgo (ML)** | *Segmentación de Pacientes (K-Means) y Alerta Financiera (Árbol)* | **D2 y D3** | **Izquierda (D2):** Barras de `Gasto Segmento Alto Impacto (%)` y dispersión `total_atenciones` vs. `costo_total_acumulado` por `nombre_segmento`. **Derecha (D3):** Donas/barras de `nivel_alerta` (`Alto/Medio/Bajo`), tarjeta `Exactitud Clasificador` y tabla de atenciones con `probabilidad_riesgo >= 0.70`. |

---

## 3. Exportación final
1. Guardar el archivo en `powerbi/INF432_PF_Humble_Informes.pbix`.
2. Exportar todas las páginas desde **Archivo → Exportar → Exportar a PDF** y guardarlo como `powerbi/INF432_PF_Humble_Informes.pdf`.
3. Tomar capturas limpias de cada una de las 5 páginas para insertarlas en la Sección 8 del Informe Técnico y en la Lámina 15 de las Diapositivas.

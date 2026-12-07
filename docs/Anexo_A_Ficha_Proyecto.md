# Anexo A. Ficha del Proyecto — INF432

| Campo | Detalle |
| :--- | :--- |
| **Nombre del equipo** | Humble |
| **Integrantes** | 1. Jimenez Duarte Nils Jonathan — Registro `222008741`<br>2. Orellana Escobar Isaac — Registro `222056541`<br>3. Soto Montaño Gabriel — Registro `222058102` |
| **Rubro y organización / escenario** | **Salud** — Hospital General de Massachusetts (escenario clínico-financiero construido sobre datos públicos históricos 2011–2022). |
| **Base de datos elegida** | 1) *Hospital Patient Records* (Maven Analytics / SyntheticMass MITRE, licencia abierta)<br>2) *Calendario oficial de feriados EE. UU. / MA* (Nager.Date Public Holidays API) + *Clima histórico diario de Boston* (Open-Meteo Archive API, CC BY 4.0). |
| **Enlace al repositorio de GitHub** | [IsaacNew123456/INF432_PF_HUMBLE](https://github.com/IsaacNew123456/INF432_PF_HUMBLE) |
| **Decisión 1 (decisor, frecuencia, KPI)** | **Planificar la capacidad mensual de atenciones y el presupuesto operativo hospitalario** · *Decisor:* Dirección Médica / Operaciones · *Frecuencia:* Mensual · *KPI:* `MAPE = (100/n) * SUM(|Real - Pronóstico| / Real)` y tasa de variación intermensual. |
| **Decisión 2 (decisor, frecuencia, KPI)** | **Asignar pacientes a programas de seguimiento preventivo y control de alto costo** · *Decisor:* Jefe de Gestión Clínica · *Frecuencia:* Trimestral · *KPI:* `Costo medio por segmento = SUM(Costo Total) / N.º de Pacientes` y % del gasto total concentrado en el clúster crítico. |
| **Decisión 3 (decisor, frecuencia, KPI)** | **Prevenir brechas de financiamiento y priorizar desde el ingreso la revisión de posibles coberturas insuficientes** · *Decisor:* Jefe de Facturación y Convenios · *Frecuencia:* Semanal / Por ingreso · *KPI:* `Tasa de riesgo financiero (%) = (Atenciones con cobertura < 50% / Total atenciones) * 100`. |
| **Fuentes de datos** | **Fuente 1 (CSV):** `encounters.csv` (27.891 filas), `procedures.csv` (47.701 filas), `patients.csv` (974 filas), `payers.csv` (10 filas), `organizations.csv` (1 fila) — Período `2011-01-02` a `2022-02-05`.<br>**Fuente 2 (JSON):** `us_holidays_2011_2022.json` (194 registros) y `boston_weather_2011_2022.json` (4.383 registros diarios) — Período `2011-01-01` a `2022-12-31`. |
| **Serie para Prophet y ARIMA** | **Variable:** Cantidad mensual de atenciones médicas (`total_atenciones`) · **Agregación:** Mensual · **N.º de períodos:** **133 meses completos** (`2011-01` a `2022-01`, excluyendo febrero 2022 por corte parcial el día 5). |
| **Otros dos algoritmos y decisión que apoya cada uno** | 1. **Agrupamiento (K-Means):** Segmentación de pacientes según frecuencia de uso, costo acumulado, cobertura y emergencias → apoya la **Decisión 2**.<br>2. **Clasificación (Árbol de Decisión):** Predicción de atenciones con riesgo financiero / cobertura insuficiente (`< 50%` cubierto por aseguradora) → apoya la **Decisión 3**. |

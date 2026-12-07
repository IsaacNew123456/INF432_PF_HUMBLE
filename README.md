# INF432 · Proyecto Final · Grupo Humble

**Sistema de Soporte a la Toma de Decisiones Clínico-Financieras (Data Warehouse por Capas, Minería de Datos e Informes en Power BI)**

- **Universidad:** Universidad Autónoma «Gabriel René Moreno» (UAGRM) — FICCT
- **Asignatura:** INF432 · Sistemas para el Soporte a la Toma de Decisiones (Gestión II/2026)
- **Grupo:** Humble
- **Integrantes:**
  1. Jimenez Duarte Nils Jonathan — Registro `222008741`
  2. Orellana Escobar Isaac — Registro `222056541`
  3. Soto Montaño Gabriel — Registro `222058102`

---

## 1. Rubro, Organización y Decisiones Apoyadas

- **Rubro:** Salud (gestión operativa, clínica y de convenios hospitalarios).
- **Escenario organizacional:** Hospital General de Massachusetts (escenario construido sobre registros históricos públicos `2011–2022`).
- **Matriz de decisiones:**
  - **D1 (Dirección Médica / Operaciones · Mensual):** Planificar la capacidad mensual de atenciones médicas y el presupuesto operativo (*Prophet + ARIMA + Referencia Naïve Estacional*).
  - **D2 (Jefe de Gestión Clínica · Trimestral):** Asignar pacientes a programas de seguimiento preventivo y control de alto costo (*Agrupamiento K-Means*).
  - **D3 (Jefe de Facturación y Convenios · Semanal / Por ingreso):** Prevenir brechas de financiamiento y auditar coberturas insuficientes (`< 50 %`) antes del alta (*Clasificación con Árbol de Decisión*).

---

## 2. Fuentes de Datos Heterogéneas (Cita APA 7)

1. **Fuente 1 (CSV — Registros hospitalarios):** Maven Analytics & MITRE Corporation. (2023). *Hospital Patient Records (Massachusetts General Hospital / SyntheticMass)* [Conjunto de datos: `patients.csv`, `payers.csv`, `organizations.csv`, `encounters.csv`, `procedures.csv`]. Maven Analytics Data Playground. https://mavenanalytics.io/data-playground *(27.891 atenciones, 47.701 procedimientos, 974 pacientes; 2011-01-02 a 2022-02-05)*.
2. **Fuente 2A (JSON — Feriados oficiales EE. UU. / MA):** Nager.Date. (2026). *Public Holidays API v3 — United States (2011–2022)* [Conjunto de datos JSON]. https://date.nager.at/api/v3/PublicHolidays
3. **Fuente 2B (JSON — Clima histórico diario de Boston):** Zippenfenig, P. (2023). *Open-Meteo Historical Weather API (Boston, MA: 2011–2022)* [Conjunto de datos JSON, CC BY 4.0]. Open-Meteo. https://open-meteo.com/

---

## 3. Estructura del Repositorio

```text
INF432_PF_Humble/
├── README.md
├── .gitignore
├── data/
│   ├── raw/                     # Fuentes originales CSV y JSON (< 17 MB en total)
│   └── processed/               # Resúmenes JSON de métricas generados por los notebooks
├── sql/
│   ├── 00_base_y_esquemas/      # Creación de DW_Humble_Final, esquemas y tablas de control
│   ├── 01_bronze/               # Tablas crudas y SP bronze.sp_cargar_bronze
│   ├── 02_silver/               # Tablas limpias sin PII y SP silver.sp_cargar_silver
│   ├── 03_gold/                 # Modelo estrella (SCD1/SCD2), índices, vistas y SP gold.sp_cargar_gold
│   ├── 04_consultas/            # 6 consultas analíticas OLAP (ROLLUP, CUBE, LAG, RANK, NTILE)
│   └── ejecutar_todo.sql        # Reconstrucción completa desde una BD vacía
├── mineria/
│   ├── requirements.txt
│   ├── figuras/                 # Gráficas generadas por los notebooks y diagramas
│   ├── 01_prophet.ipynb
│   ├── 02_arima_y_comparacion.ipynb
│   ├── 03_kmeans_pacientes.ipynb
│   └── 04_arbol_riesgo_financiero.ipynb
├── powerbi/
│   ├── INF432_PF_Humble_Informes.pbix
│   ├── INF432_PF_Humble_Informes.pdf
│   ├── Guia_Construccion_PowerBI_y_DAX.md
│   └── Medidas_DAX.dax
└── docs/
    ├── Anexo_A_Ficha_Proyecto.md
    ├── INF432_PF_Humble_Informe.docx / .pdf
    ├── INF432_PF_Humble_Bitacora_ETL.docx / .pdf
    └── INF432_PF_Humble_Diapositivas.pptx / .pdf
```

---

## 4. Cómo Reconstruir Todo Desde Cero

### Requisitos previos
- **SQL Server 2019+** (instancia local con autenticación de Windows).
- **Python 3.11–3.13** y **Power BI Desktop**.

### Paso 1: Reconstruir Data Warehouse (Bronce → Plata → Oro)
Desde la raíz del repositorio `INF432_PF_Humble`, ejecutar en PowerShell o CMD (ajustando `-v RutaRaw` a la ruta absoluta de `data\raw` en su equipo):

```powershell
$env:RutaRaw = Join-Path $PWD 'data\raw'
sqlcmd -S '.\SQLEXPRESS' -E -C -I -f 65001 -b -i sql\ejecutar_todo.sql
```

Para ejecutar las 6 consultas analíticas sobre la capa Oro:
```powershell
sqlcmd -S '.\SQLEXPRESS' -E -C -I -f 65001 -b -i sql\04_consultas\01_consultas_analiticas.sql
```

### Paso 2: Ejecutar Minería de Datos en Python (en orden 01 → 04)
```powershell
python -m venv .venv
.venv\Scripts\pip install -r mineria\requirements.txt
cd mineria
..\.venv\Scripts\python.exe -m jupyter nbconvert --to notebook --execute --inplace 01_prophet.ipynb
..\.venv\Scripts\python.exe -m jupyter nbconvert --to notebook --execute --inplace 02_arima_y_comparacion.ipynb
..\.venv\Scripts\python.exe -m jupyter nbconvert --to notebook --execute --inplace 03_kmeans_pacientes.ipynb
..\.venv\Scripts\python.exe -m jupyter nbconvert --to notebook --execute --inplace 04_arbol_riesgo_financiero.ipynb
```

### Paso 3: Abrir o actualizar Power BI

Para revisar los datos incluidos, extraiga el paquete y abra **powerbi/INF432_PF_Humble_Informes.pbix** en Power BI Desktop. Para actualizar el tablero, use el PBIP con sus carpetas de informe y modelo, reconstruya `DW_Humble_Final` y ejecute los notebooks. Si usa otra instancia, cambie el origen de datos en Power BI Desktop.

Si durante la actualización SQL Server informa falta de memoria, cierre copias adicionales de Power BI. En el archivo activo, elija **Archivo > Opciones y configuración > Opciones > Archivo actual > Carga de datos > Carga paralela de tablas > Una** y actualice una vez. Revise el total de atenciones y el perfil de alto impacto antes de guardar el PBIX y exportar el PDF.

<p align="center">
  <img src="assets/Imagen1.png" alt="Eurus Farmacias Logo" width="420"/>
</p>

# Eurus Farmacias — End-to-End Pharmaceutical Data Engineering & BI Warehouse (PostgreSQL)

Repositorio de **Ingeniería de Datos y Business Intelligence** construido a partir de **7 años de operación real (2020–2026)** de un grupo de 3 farmacias (**Sucursales S, C y Y**).

El proyecto transforma fuentes operativas heterogéneas —bases de datos de punto de venta (POS Firebird), bitácoras transaccionales de inventario, más de 150 libros mensuales de ventas en Excel, hojas contables de compras semanales y catálogos farmacológicos— en un **Data Warehouse relacional de 7 tablas en PostgreSQL** diseñado para análisis comercial, farmacoeconómico y de cadena de suministro farmacéutica.

> **Nota sobre confidencialidad financiera:** Los montos monetarios en pesos mexicanos (`price_jul26`, `cost_jul26`, `sale_mxn`, `gross_profit_mxn`, `amount_mxn`) en `data/processed/` han sido escalados mediante un factor constante (`ANONYMIZE_FACTOR`) que preserva de forma exacta los márgenes brutos, razones financieras, correlaciones estadísticas, participación por categoría y curvas de Pareto (ABC).

---

## Alcance del Proyecto en Cifras

- **7 años de historia operacional** (Enero 2020 – Octubre 2026) en **3 sucursales (`S`, `C`, `Y`)**.
- **414,985 movimientos transaccionales de inventario** auditados y ordenados cronológicamente.
- **8,248 registros de catálogo por sucursal** (**4,043 códigos UPC/internos únicos**) clasificados en **6 categorías departamentales** (`GENERICO`, `PATENTE`, `PERFUMERIA`, `REBOTICA`, `BEBES` y `SIN DEPARTAMENTO`).
- **1,891 medicamentos genéricos** vinculados a **400 principios activos** y **21 grupos terapéuticos** (*Enfermedades Infecciosas y Parasitarias*, *Analgesia*, *Gastroenterología*, *Neumología*, *Cardiología*, *Endocrinología y Metabolismo*, etc.).
- **4,577 cortes diarios de venta y utilidad bruta** y **2,398 registros semanales de compras a proveedores, traspasos intersucursal y gastos operativos**.

---

## Estructura del Repositorio

```text
EURUS/
├── README.md                              # Documentación ejecutiva y técnica del proyecto
├── .gitignore                             # Excluye bases POS crudas (.fdb) y libros Excel fuente
├── requirements.txt                       # Dependencias de Python para el pipeline ETL
├── assets/
│   └── Imagen1.png                        # Identidad visual de Eurus Farmacias
├── sql/
│   ├── 01_schema.sql                      # DDL de las 7 tablas en PostgreSQL, índices e instrucciones \copy
│   └── 02_pharma_bi_views.sql             # 5 vistas analíticas para Power BI / Tableau
├── notebooks/
│   ├── descriptions.ipynb                 # Normalización NLP/Regex para medicamentos (Deptos 1 y 2)
│   ├── descriptions_d3.ipynb              # Taxonomía estructurada para Perfumería (Depto 3)
│   ├── descriptions_d4.ipynb              # Taxonomía estructurada para Rebotica y Curación (Depto 4)
│   ├── products.ipynb                     # Construcción del catálogo maestro products.csv
│   ├── active_ingredients.ipynb           # Clasificación por principio activo y grupo terapéutico
│   ├── inventory_movements.ipynb          # Limpieza de 415k movimientos POS, DST y validación de stock
│   ├── daily_sales.ipynb                  # Consolidación de ventas diarias y correlación cruzada vs POS
│   ├── purchases.ipynb                    # Extracción matricial de compras semanales y traspasos
│   └── workspace.ipynb                    # Consultas exploratorias de auditoría de movimientos
└── data/
    ├── raw/                               # Fuentes crudas (.fdb, HISTO_INV_*.csv, +150 Excels) [Ignorado en Git]
    ├── reference/                         # Catálogos de dominio y reglas manuales versionadas
    │   ├── groups.md                      # 21 especialidades terapéuticas y principios activos
    │   ├── products_update.txt            # Altas manuales y códigos centinela (00, 000)
    │   ├── department_changes.csv         # Reclasificaciones departamentales auditadas
    │   └── description_changes.csv        # Ajustes puntuales de descripción entre sucursales
    ├── reviews/                           # Libros Excel de auditoría Human-in-the-Loop [Ignorado en Git]
    └── processed/                         # Tablas limpias y anonimizadas listas para PostgreSQL
        ├── branches.csv                   # 3 sucursales
        ├── departments.csv                # 6 departamentos
        ├── products.csv                   # 8,248 productos por sucursal
        ├── active_ingredients.csv         # 1,891 medicamentos genéricos clasificados
        ├── movements.csv                  # 414,985 movimientos de inventario
        ├── daily_sales.csv                # 4,577 registros de venta y utilidad diaria
        └── purchases.csv                  # 2,398 registros semanales de compras y traspasos
```

---

## Modelo Relacional en PostgreSQL (7 Tablas)

```mermaid
erDiagram
    BRANCHES {
        varchar branch_id PK "S, C, Y"
        varchar name "Nombre de la sucursal"
        date opened_on "Fecha de apertura"
        varchar status "Estado operativo"
    }

    DEPARTMENTS {
        int department_id PK "0..5"
        text description "GENERICO, PATENTE, PERFUMERIA, REBOTICA, BEBES"
    }

    PRODUCTS {
        varchar branch_id PK,FK "Sucursal (S, C, Y)"
        varchar upc PK "Código de barras EAN/UPC o código interno"
        text description "Descripción homologada"
        numeric price_jul26 "Precio de venta (MXN escalado)"
        numeric cost_jul26 "Costo de reposición (MXN escalado)"
        int department_id FK "Departamento comercial/farmacéutico"
    }

    ACTIVE_INGREDIENTS {
        varchar upc PK "UPC del medicamento genérico (Depto 1)"
        varchar generic_group "Grupo terapéutico (21 especialidades)"
        text description "Principio activo estandarizado (400 sustancias)"
    }

    INVENTORY_MOVEMENTS {
        int movement_id PK "Secuencia cronológica global"
        varchar branch_id FK "Sucursal (S, C, Y)"
        timestamp occurred_at "Fecha/hora corregida (sin desfase DST)"
        varchar upc FK "Código homologado con products"
        char type_of_move "s:Salida, a:Ajuste, e:Entrada, d:Devolución"
        numeric stock_before "Existencia previa al movimiento"
        numeric quantity "Cantidad del movimiento"
    }

    DAILY_SALES {
        date sale_date PK "Fecha de operación"
        varchar branch_id PK,FK "Sucursal (S, C, Y)"
        numeric sale_mxn "Venta bruta diaria (NULL en días cerrados)"
        numeric gross_profit_mxn "Utilidad bruta diaria (NULL en días cerrados)"
    }

    PURCHASES {
        date week_start PK "Lunes de la semana contable"
        varchar supplier PK "Proveedor o sucursal origen homologado"
        varchar branch_id PK,FK "Sucursal destino (S, C, Y)"
        numeric amount_mxn "Monto semanal (MXN escalado)"
        varchar record_type PK "COMPRA_PROVEEDOR, TRASPASO_INTERSUCURSAL, OTROS_GASTOS"
    }

    BRANCHES ||--o{ PRODUCTS : "branch_id"
    DEPARTMENTS ||--o{ PRODUCTS : "department_id"
    PRODUCTS ||--o{ INVENTORY_MOVEMENTS : "branch_id, upc"
    ACTIVE_INGREDIENTS ||--o{ PRODUCTS : "upc"
    BRANCHES ||--o{ DAILY_SALES : "branch_id"
    BRANCHES ||--o{ PURCHASES : "branch_id"
```

---

## Arquitectura del Pipeline ETL y Retos Técnicos Resueltos

```mermaid
flowchart LR
    subgraph Raw["1. Fuentes Crudas (data/raw)"]
        POS["POS Firebird (.fdb)\nHISTO_INV_*.csv\nPRODUCTOS_*.csv"]
        XLS_M["+150 Libros Mensuales\nde Ventas (.xlsx)"]
        XLS_C["Libros Anuales\nCompras 2023-2026 (.xlsx)"]
        GEN["Catálogo Genérico.xlsx\ny groups.md"]
    end

    subgraph ETL["2. Pipelines Python / Pandas (notebooks/)"]
        N1["descriptions*.ipynb\n& products.ipynb"]
        N2["active_ingredients.ipynb"]
        N3["inventory_movements.ipynb"]
        N4["daily_sales.ipynb"]
        N5["purchases.ipynb"]
    end

    subgraph PG["3. PostgreSQL Data Warehouse (sql/)"]
        DB[("7 Tablas Relacionales\n+ 5 Vistas de BI Farmacéutico")]
    end

    POS --> N1 --> DB
    GEN --> N2 --> DB
    POS --> N3 --> DB
    XLS_M --> N4 --> DB
    XLS_C --> N5 --> DB
```

### 1. Master Data Management (MDM) y Homologación Farmacéutica (`descriptions*.ipynb`, `products.ipynb`)
- **Reparación de Mojibake a nivel de bytes**: Reversión programática de cadenas UTF-8 corrompidas al abrirse como `cp1252` en Excel (`CortauÃ±as` → `CORTAUÑAS`) y restauración de códigos internos que Excel convirtió en números de serie de fecha (`46042` → `20-1`).
- **Estandarización gramatical por departamento**:
  - **Medicamentos (Deptos 1 y 2)**: Estructura `<FÁRMACO> (<LABORATORIO>) <DOSIS> <CANTIDAD><UNIDAD>` (ej. `FINASTERIDA (AVIVIA) 5MG 30TAB`), homologando unidades farmacéuticas (`TAB`, `CAP`, `AMP`, `FCO`, `OVU`, `SOB`, `SUP`, `MG`, `MCG`, `ML`).
  - **Perfumería y Rebotica (Deptos 3 y 4)**: Estructura `<TIPO> <MARCA> <PALABRAS_CLAVE> <CONTENIDO_NETO>` (`ACEITE JALOMA OLIVO 50ML`, `DES ROLL-ON NIVEA TONO NAT`), permitiendo análisis por marca y tipo de insumo.
- **Unificación multisucursal de códigos EAN/UPC**: Algoritmo de resolución de discrepancias basado en bolsas de tokens, puntaje de completitud (laboratorio + dosis + presentación) y auditoría *Human-in-the-Loop* en Excel.

### 2. Clasificación Farmacológica y Terapéutica (`active_ingredients.ipynb`)
- Resolución de entidades en 3 niveles para vincular cada UPC del departamento de Genéricos con su principio activo y grupo terapéutico: (1) coincidencia exacta de UPC, (2) llave normalizada de descripción, y (3) extracción por prefijo del nombre del fármaco antes del laboratorio o gramaje.
- Corrección de 39 erratas médicas, normalización de sales (`BROMURO DE PINAVERIO` → `PINAVERIO`) y emparejamiento invariante al orden en medicamentos combinados (`TRAMADOL/PARACETAMOL` = `PARACETAMOL-TRAMADOL`).

### 3. Corrección Algorítmica de Horario de Verano y Auditoría de Stock (`inventory_movements.ipynb`)
- **Desfase por abolición del horario de verano en México (post-2022)**: Aunque México eliminó el horario de verano en octubre de 2022, los relojes de las cajas POS continuaron adelantándose 1 hora entre abril y octubre en temporadas posteriores. El pipeline detecta los días afectados mediante anomalías en la hora de cierre (ventas posteriores a las 21:35 hrs) e interpolación de huecos, identificando incluso ajustes manuales de reloj a mitad de jornada.
- **Validación matemática de continuidad de existencias**: Verificación secuencial entre movimientos consecutivos del mismo producto y sucursal ($S_{t+1} = S_t + Q_t$ en entradas, $S_t - Q_t$ en salidas y $Q_t$ en ajustes), identificando conteos paralelos cuando un producto cambió de código en el POS.

### 4. Alineación de Series de Tiempo por Correlación Cruzada (`daily_sales.ipynb`, `purchases.ipynb`)
- Los libros mensuales de ventas utilizaban periodos de corte no calendáricos (del día 6 al 5 en `S`; del 25 al 24 en `Y`). Para verificar la asignación de fechas, se construyó una serie sintética de ingresos diarios a partir de las salidas del POS ($\sum Q_{\text{salida}} \times P_{\text{jul26}}$) y se calculó la correlación de Pearson para desfases de $-7$ a $+7$ días, detectando desfases de numeración de 5 días y logrando una **correlación mediana de 0.99 en desfase 0**.
- Desagregación de hojas matriciales semanales (`Compras 2023–2026`), conciliando totales contables por semana y separando compras a proveedores (`COMPRA_PROVEEDOR`), traspasos entre sucursales (`TRASPASO_INTERSUCURSAL`) y gastos operativos (`OTROS_GASTOS`).

---

## Vistas Analíticas de Business Intelligence (`sql/02_pharma_bi_views.sql`)

| Vista SQL | Caso de Uso en Business Intelligence Farmacéutico |
| :--- | :--- |
| `vw_therapeutic_group_performance` | Unidades dispensadas, ingreso estimado, costo, utilidad bruta y margen porcentual por **grupo terapéutico** y **principio activo**. |
| `vw_product_abc_classification` | Segmentación **Pareto ABC** (80% / 15% / 5%) del catálogo de cada sucursal por contribución al ingreso y detección de SKUs sin rotación. |
| `vw_monthly_financial_reconciliation` | Estado de resultados operativo mensual por sucursal: ventas brutas, margen bruto, compras a mayoristas, traspasos netos y **Purchase-to-Sales Ratio**. |
| `vw_inventory_shrinkage_audit` | Cuantificación de mermas y sobrantes derivados de ajustes de inventario (`type_of_move = 'a'`) valorizados a costo de reposición por departamento. |
| `vw_seasonal_epidemiology_trends` | Serie de tiempo mensual por especialidad médica para analizar patrones estacionales (ej. picos invernales en *Neumología* e *Infecciosas* vs. demanda estable en *Cardiología* y *Endocrinología*). |

---

## Reproducción y Carga en PostgreSQL

1. **Instalar dependencias de Python:**
   ```bash
   pip install -r requirements.txt
   ```
2. **Crear el esquema de 7 tablas y cargar los CSV procesados en PostgreSQL:**
   ```bash
   psql -U postgres -d eurus -f sql/01_schema.sql
   psql -U postgres -d eurus -c "\copy products FROM 'data/processed/products.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');"
   psql -U postgres -d eurus -c "\copy active_ingredients FROM 'data/processed/active_ingredients.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');"
   psql -U postgres -d eurus -c "\copy inventory_movements FROM 'data/processed/movements.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');"
   psql -U postgres -d eurus -c "\copy daily_sales FROM 'data/processed/daily_sales.csv' WITH (FORMAT csv, HEADER true, NULL '', ENCODING 'UTF8');"
   psql -U postgres -d eurus -c "\copy purchases FROM 'data/processed/purchases.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');"
   ```
3. **Crear las vistas analíticas de Business Intelligence:**
   ```bash
   psql -U postgres -d eurus -f sql/02_pharma_bi_views.sql
   ```

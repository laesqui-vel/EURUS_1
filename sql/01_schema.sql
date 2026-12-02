-- =============================================================================
-- EURUS FARMACIAS - PostgreSQL Data Warehouse Schema (7 Tables)
-- =============================================================================
-- Orden de creación:
--   1. branches             (Catálogo de sucursales)
--   2. departments          (Catálogo de departamentos comerciales/farmacéuticos)
--   3. products             (Catálogo maestro de productos por sucursal)
--   4. active_ingredients   (Principios activos y grupos terapéuticos - Depto 1)
--   5. inventory_movements  (Historial transaccional de inventario POS)
--   6. daily_sales          (Cortes diarios de ventas y utilidad bruta)
--   7. purchases            (Compras semanales a proveedores, traspasos y gastos)
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- 1. Tabla: branches
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS branches (
    branch_id VARCHAR(1) PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    opened_on DATE NOT NULL,
    status VARCHAR(20) NOT NULL
);

INSERT INTO branches (branch_id, name, opened_on, status) VALUES
    ('S', 'SUCURSAL S', '2020-01-05', 'ACTIVA-PRINCIPAL'),
    ('C', 'SUCURSAL C', '2021-01-05', 'EN PROCESO DE CIERRE'),
    ('Y', 'SUCURSAL Y', '2022-01-29', 'ACTIVA-EN CRECIMIENTO')
ON CONFLICT (branch_id) DO NOTHING;

-- -----------------------------------------------------------------------------
-- 2. Tabla: departments
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS departments (
    department_id INTEGER PRIMARY KEY,
    description TEXT NOT NULL
);

INSERT INTO departments (department_id, description) VALUES
    (0, 'SIN DEPARTAMENTO'),
    (1, 'GENERICO'),
    (2, 'PATENTE'),
    (3, 'PERFUMERIA'),
    (4, 'REBOTICA'),
    (5, 'BEBES')
ON CONFLICT (department_id) DO NOTHING;

-- -----------------------------------------------------------------------------
-- 3. Tabla: products
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS products (
    branch_id VARCHAR(1) NOT NULL REFERENCES branches(branch_id),
    upc VARCHAR(50) NOT NULL,
    description TEXT NOT NULL,
    price_jul26 NUMERIC(12, 2) NOT NULL CHECK (price_jul26 >= 0),
    cost_jul26 NUMERIC(12, 2) NOT NULL CHECK (cost_jul26 >= 0),
    department_id INTEGER NOT NULL REFERENCES departments(department_id),
    PRIMARY KEY (branch_id, upc)
);

CREATE INDEX IF NOT EXISTS idx_products_upc ON products(upc);
CREATE INDEX IF NOT EXISTS idx_products_department ON products(department_id);

-- -----------------------------------------------------------------------------
-- 4. Tabla: active_ingredients
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS active_ingredients (
    upc VARCHAR(50) PRIMARY KEY,
    generic_group VARCHAR(100) NOT NULL,
    description TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_active_ingredients_group ON active_ingredients(generic_group);
CREATE INDEX IF NOT EXISTS idx_active_ingredients_desc ON active_ingredients(description);

-- -----------------------------------------------------------------------------
-- 5. Tabla: inventory_movements
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS inventory_movements (
    movement_id INTEGER PRIMARY KEY,
    branch_id VARCHAR(1) NOT NULL,
    occurred_at TIMESTAMP NOT NULL,
    upc VARCHAR(50) NOT NULL,
    type_of_move CHAR(1) NOT NULL CHECK (type_of_move IN ('e', 'a', 's', 'd')),
    stock_before NUMERIC(12, 2) NOT NULL,
    quantity NUMERIC(12, 2) NOT NULL,
    FOREIGN KEY (branch_id, upc) REFERENCES products(branch_id, upc)
);

CREATE INDEX IF NOT EXISTS idx_movements_branch_date ON inventory_movements(branch_id, occurred_at);
CREATE INDEX IF NOT EXISTS idx_movements_branch_upc ON inventory_movements(branch_id, upc);
CREATE INDEX IF NOT EXISTS idx_movements_type ON inventory_movements(type_of_move);

-- -----------------------------------------------------------------------------
-- 6. Tabla: daily_sales
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS daily_sales (
    sale_date DATE NOT NULL,
    branch_id VARCHAR(1) NOT NULL REFERENCES branches(branch_id),
    sale_mxn NUMERIC(12, 2) CHECK (sale_mxn > 0),
    gross_profit_mxn NUMERIC(12, 2) CHECK (gross_profit_mxn >= 0 AND gross_profit_mxn <= sale_mxn),
    PRIMARY KEY (sale_date, branch_id)
);

CREATE INDEX IF NOT EXISTS idx_daily_sales_branch ON daily_sales(branch_id, sale_date);

-- -----------------------------------------------------------------------------
-- 7. Tabla: purchases
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS purchases (
    week_start DATE NOT NULL,
    supplier VARCHAR(100) NOT NULL,
    branch_id VARCHAR(1) NOT NULL REFERENCES branches(branch_id),
    amount_mxn NUMERIC(12, 2) NOT NULL,
    record_type VARCHAR(30) NOT NULL CHECK (
        record_type IN ('COMPRA_PROVEEDOR', 'TRASPASO_INTERSUCURSAL', 'OTROS_GASTOS')
    ),
    PRIMARY KEY (week_start, supplier, branch_id, record_type)
);

CREATE INDEX IF NOT EXISTS idx_purchases_branch_week ON purchases(branch_id, week_start);
CREATE INDEX IF NOT EXISTS idx_purchases_supplier ON purchases(supplier);

COMMIT;

-- =============================================================================
-- Instrucciones de carga desde psql (ejecutar desde la raíz del repositorio):
-- =============================================================================
-- \copy branches FROM 'data/processed/branches.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
-- \copy departments FROM 'data/processed/departments.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
-- \copy products FROM 'data/processed/products.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
-- \copy active_ingredients FROM 'data/processed/active_ingredients.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
-- \copy inventory_movements FROM 'data/processed/movements.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
-- \copy daily_sales FROM 'data/processed/daily_sales.csv' WITH (FORMAT csv, HEADER true, NULL '', ENCODING 'UTF8');
-- \copy purchases FROM 'data/processed/purchases.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');

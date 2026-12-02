-- =============================================================================
-- EURUS FARMACIAS - Vistas Analíticas para Business Intelligence Farmacéutico
-- =============================================================================
-- Estas vistas están diseñadas para conectarse directamente a herramientas de
-- visualización (Power BI, Tableau, Looker Studio) y responder preguntas clave
-- del negocio farmacéutico:
--   1. vw_therapeutic_group_performance      (Rentabilidad y rotación por especialidad médica)
--   2. vw_product_abc_classification         (Clasificación Pareto ABC por sucursal y depto)
--   3. vw_monthly_financial_reconciliation   (Ventas, margen, compras, traspasos y gastos por mes)
--   4. vw_inventory_shrinkage_audit          (Auditoría de ajustes de inventario y mermas)
--   5. vw_seasonal_epidemiology_trends       (Estacionalidad mensual por grupo terapéutico)
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Desempeño Farmacoeconómico por Grupo Terapéutico y Principio Activo
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_therapeutic_group_performance AS
SELECT
    m.branch_id,
    b.name AS branch_name,
    ai.generic_group,
    ai.description AS active_ingredient,
    COUNT(DISTINCT p.upc) AS active_skus,
    COUNT(m.movement_id) AS dispensing_events,
    ROUND(SUM(m.quantity), 2) AS units_dispensed,
    ROUND(SUM(m.quantity * p.price_jul26), 2) AS estimated_revenue_mxn,
    ROUND(SUM(m.quantity * p.cost_jul26), 2) AS estimated_cogs_mxn,
    ROUND(SUM(m.quantity * (p.price_jul26 - p.cost_jul26)), 2) AS estimated_gross_profit_mxn,
    ROUND(
        100.0 * SUM(m.quantity * (p.price_jul26 - p.cost_jul26))
        / NULLIF(SUM(m.quantity * p.price_jul26), 0),
        2
    ) AS gross_margin_pct
FROM inventory_movements m
JOIN products p
    ON m.branch_id = p.branch_id AND m.upc = p.upc
JOIN active_ingredients ai
    ON p.upc = ai.upc
JOIN branches b
    ON m.branch_id = b.branch_id
WHERE m.type_of_move = 's'
  AND p.department_id = 1
GROUP BY m.branch_id, b.name, ai.generic_group, ai.description;

-- -----------------------------------------------------------------------------
-- 2. Clasificación ABC de Catálogo por Valor de Venta y Margen (Pareto 80/15/5)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_product_abc_classification AS
WITH product_sales AS (
    SELECT
        p.branch_id,
        p.department_id,
        d.description AS department_name,
        p.upc,
        p.description AS product_description,
        p.price_jul26,
        p.cost_jul26,
        COALESCE(SUM(CASE WHEN m.type_of_move = 's' THEN m.quantity ELSE 0 END), 0) AS units_sold,
        COALESCE(SUM(CASE WHEN m.type_of_move = 's' THEN m.quantity * p.price_jul26 ELSE 0 END), 0) AS revenue_mxn,
        COALESCE(SUM(CASE WHEN m.type_of_move = 's' THEN m.quantity * (p.price_jul26 - p.cost_jul26) ELSE 0 END), 0) AS profit_mxn
    FROM products p
    JOIN departments d
        ON p.department_id = d.department_id
    LEFT JOIN inventory_movements m
        ON p.branch_id = m.branch_id AND p.upc = m.upc
    WHERE p.department_id > 0
    GROUP BY p.branch_id, p.department_id, d.description, p.upc, p.description, p.price_jul26, p.cost_jul26
),
pareto AS (
    SELECT
        *,
        SUM(revenue_mxn) OVER (PARTITION BY branch_id) AS branch_total_revenue,
        SUM(revenue_mxn) OVER (
            PARTITION BY branch_id
            ORDER BY revenue_mxn DESC, upc
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS cumulative_revenue
    FROM product_sales
)
SELECT
    branch_id,
    department_id,
    department_name,
    upc,
    product_description,
    price_jul26,
    cost_jul26,
    ROUND(units_sold, 2) AS units_sold,
    ROUND(revenue_mxn, 2) AS revenue_mxn,
    ROUND(profit_mxn, 2) AS profit_mxn,
    ROUND(100.0 * cumulative_revenue / NULLIF(branch_total_revenue, 0), 2) AS cumulative_revenue_pct,
    CASE
        WHEN units_sold = 0 THEN 'SIN ROTACION'
        WHEN cumulative_revenue / NULLIF(branch_total_revenue, 0) <= 0.80 THEN 'A'
        WHEN cumulative_revenue / NULLIF(branch_total_revenue, 0) <= 0.95 THEN 'B'
        ELSE 'C'
    END AS abc_category
FROM pareto;

-- -----------------------------------------------------------------------------
-- 3. Conciliación Financiera Mensual: Ventas vs. Compras, Traspasos y Gastos
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_monthly_financial_reconciliation AS
WITH monthly_sales AS (
    SELECT
        DATE_TRUNC('month', sale_date)::DATE AS month_start,
        branch_id,
        COUNT(*) AS calendar_days,
        COUNT(sale_mxn) AS operating_days,
        ROUND(SUM(sale_mxn), 2) AS gross_sales_mxn,
        ROUND(SUM(gross_profit_mxn), 2) AS gross_profit_mxn,
        ROUND(AVG(sale_mxn), 2) AS avg_daily_sale_mxn
    FROM daily_sales
    GROUP BY DATE_TRUNC('month', sale_date)::DATE, branch_id
),
monthly_purchases AS (
    SELECT
        DATE_TRUNC('month', week_start)::DATE AS month_start,
        branch_id,
        ROUND(SUM(CASE WHEN record_type = 'COMPRA_PROVEEDOR' THEN amount_mxn ELSE 0 END), 2) AS supplier_purchases_mxn,
        ROUND(SUM(CASE WHEN record_type = 'TRASPASO_INTERSUCURSAL' THEN amount_mxn ELSE 0 END), 2) AS net_interbranch_transfers_mxn,
        ROUND(SUM(CASE WHEN record_type = 'OTROS_GASTOS' THEN amount_mxn ELSE 0 END), 2) AS other_expenses_mxn
    FROM purchases
    GROUP BY DATE_TRUNC('month', week_start)::DATE, branch_id
)
SELECT
    COALESCE(s.month_start, p.month_start) AS month_start,
    COALESCE(s.branch_id, p.branch_id) AS branch_id,
    s.operating_days,
    s.gross_sales_mxn,
    s.gross_profit_mxn,
    ROUND(100.0 * s.gross_profit_mxn / NULLIF(s.gross_sales_mxn, 0), 2) AS gross_margin_pct,
    s.avg_daily_sale_mxn,
    p.supplier_purchases_mxn,
    p.net_interbranch_transfers_mxn,
    p.other_expenses_mxn,
    ROUND(
        100.0 * (COALESCE(p.supplier_purchases_mxn, 0) + COALESCE(p.net_interbranch_transfers_mxn, 0))
        / NULLIF(s.gross_sales_mxn, 0),
        2
    ) AS purchase_to_sales_ratio_pct
FROM monthly_sales s
FULL OUTER JOIN monthly_purchases p
    ON s.month_start = p.month_start AND s.branch_id = p.branch_id
ORDER BY month_start, branch_id;

-- -----------------------------------------------------------------------------
-- 4. Auditoría de Ajustes de Inventario y Mermas (type_of_move = 'a')
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_inventory_shrinkage_audit AS
SELECT
    DATE_TRUNC('month', m.occurred_at)::DATE AS month_start,
    m.branch_id,
    p.department_id,
    d.description AS department_name,
    COUNT(m.movement_id) AS adjustment_events,
    ROUND(SUM(m.quantity - m.stock_before), 2) AS net_unit_difference,
    ROUND(SUM(CASE WHEN m.quantity < m.stock_before THEN m.quantity - m.stock_before ELSE 0 END), 2) AS shrinkage_units,
    ROUND(SUM(CASE WHEN m.quantity > m.stock_before THEN m.quantity - m.stock_before ELSE 0 END), 2) AS surplus_units,
    ROUND(SUM((m.quantity - m.stock_before) * p.cost_jul26), 2) AS net_cost_impact_mxn
FROM inventory_movements m
JOIN products p
    ON m.branch_id = p.branch_id AND m.upc = p.upc
JOIN departments d
    ON p.department_id = d.department_id
WHERE m.type_of_move = 'a'
  AND m.stock_before >= 0
GROUP BY DATE_TRUNC('month', m.occurred_at)::DATE, m.branch_id, p.department_id, d.description;

-- -----------------------------------------------------------------------------
-- 5. Tendencias Epidemiológicas y Estacionalidad Mensual por Grupo Terapéutico
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_seasonal_epidemiology_trends AS
SELECT
    DATE_TRUNC('month', m.occurred_at)::DATE AS month_start,
    EXTRACT(YEAR FROM m.occurred_at)::INT AS year,
    EXTRACT(MONTH FROM m.occurred_at)::INT AS month_number,
    m.branch_id,
    ai.generic_group,
    ROUND(SUM(m.quantity), 2) AS units_dispensed,
    ROUND(SUM(m.quantity * p.price_jul26), 2) AS estimated_revenue_mxn
FROM inventory_movements m
JOIN products p
    ON m.branch_id = p.branch_id AND m.upc = p.upc
JOIN active_ingredients ai
    ON p.upc = ai.upc
WHERE m.type_of_move = 's'
GROUP BY
    DATE_TRUNC('month', m.occurred_at)::DATE,
    EXTRACT(YEAR FROM m.occurred_at)::INT,
    EXTRACT(MONTH FROM m.occurred_at)::INT,
    m.branch_id,
    ai.generic_group
ORDER BY month_start, generic_group, branch_id;

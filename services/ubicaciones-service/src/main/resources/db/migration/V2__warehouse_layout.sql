ALTER TABLE ubicaciones.space ADD COLUMN capacity_value NUMERIC(14,2),ADD COLUMN capacity_unit VARCHAR(12),ADD COLUMN plan_x INTEGER,ADD COLUMN plan_y INTEGER,ADD COLUMN plan_width INTEGER,ADD COLUMN plan_height INTEGER;
ALTER TABLE ubicaciones.space ADD CONSTRAINT space_capacity_positive CHECK(capacity_value IS NULL OR capacity_value>0);
ALTER TABLE ubicaciones.space ADD CONSTRAINT space_capacity_unit CHECK(capacity_unit IS NULL OR capacity_unit IN ('PIEZAS','KG'));
CREATE TABLE ubicaciones.warehouse_settings(id INTEGER PRIMARY KEY CHECK(id=1),latitude NUMERIC(10,7),longitude NUMERIC(10,7),return_radius_m INTEGER NOT NULL DEFAULT 100 CHECK(return_radius_m BETWEEN 20 AND 2000),updated_by UUID,updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP);
INSERT INTO ubicaciones.warehouse_settings(id) VALUES (1);

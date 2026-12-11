CREATE TABLE pedidos.material_cut(
 id UUID PRIMARY KEY,order_id UUID NOT NULL REFERENCES pedidos.sale_order(id),allocation_id UUID NOT NULL UNIQUE,product_id UUID NOT NULL,source_piece_id UUID NOT NULL,
 source_measure NUMERIC(27,8) NOT NULL,used_measure NUMERIC(27,8) NOT NULL,waste_measure NUMERIC(27,8) NOT NULL,remaining_measure NUMERIC(27,8) NOT NULL,
 measure_unit VARCHAR(8) NOT NULL,from_remnant BOOLEAN NOT NULL,no_remainder BOOLEAN NOT NULL,
 measured_extent NUMERIC(14,4),measured_height_cm NUMERIC(14,4),actor_id UUID NOT NULL,created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

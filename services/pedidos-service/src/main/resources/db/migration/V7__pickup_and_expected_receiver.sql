ALTER TABLE pedidos.sale_order ADD COLUMN pickup_at TIMESTAMPTZ;
ALTER TABLE pedidos.sale_order ADD COLUMN receiver_phone VARCHAR(40) NOT NULL DEFAULT '';
ALTER TABLE pedidos.sale_order ADD COLUMN receiver_identification VARCHAR(40) NOT NULL DEFAULT '';
ALTER TABLE pedidos.sale_order ADD COLUMN delivery_reference VARCHAR(500) NOT NULL DEFAULT '';
CREATE INDEX sale_order_pickup_pending ON pedidos.sale_order(pickup_at) WHERE delivery_mode='RETIRO' AND state NOT IN ('CANCELADO','VENCIDO','ENTREGADO');

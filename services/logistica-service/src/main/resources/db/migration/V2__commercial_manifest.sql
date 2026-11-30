-- Adopt fields previously added by Hibernate update, without removing existing data.
ALTER TABLE logistica.despachos ADD COLUMN IF NOT EXISTS pedido_comercial_id UUID;
ALTER TABLE logistica.despachos ADD COLUMN IF NOT EXISTS numero_pedido INTEGER;
ALTER TABLE logistica.despachos ADD COLUMN IF NOT EXISTS envio_comercial_id UUID;
ALTER TABLE logistica.despachos ADD COLUMN IF NOT EXISTS carga TEXT;
ALTER TABLE logistica.pedidos ALTER COLUMN direccion_texto TYPE VARCHAR(500);

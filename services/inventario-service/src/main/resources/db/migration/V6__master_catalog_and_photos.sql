CREATE TABLE inventario.product_master(id UUID PRIMARY KEY,sku VARCHAR(40) NOT NULL UNIQUE,name VARCHAR(150) NOT NULL,category VARCHAR(60) NOT NULL,photo BYTEA,photo_thumb BYTEA,photo_type VARCHAR(30),updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP);
INSERT INTO inventario.product_master(id,sku,name,category) SELECT id,code,name,category FROM inventario.product;
ALTER TABLE inventario.product ADD COLUMN master_id UUID REFERENCES inventario.product_master(id);
UPDATE inventario.product SET master_id=id;
ALTER TABLE inventario.product ALTER COLUMN master_id SET NOT NULL;
CREATE INDEX product_master_variants_idx ON inventario.product(master_id);
CREATE FUNCTION inventario.ensure_product_master() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN
 IF NEW.master_id IS NULL THEN
  INSERT INTO inventario.product_master(id,sku,name,category) VALUES (NEW.id,NEW.code,NEW.name,NEW.category);
  NEW.master_id=NEW.id;
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER ensure_product_master BEFORE INSERT ON inventario.product FOR EACH ROW EXECUTE FUNCTION inventario.ensure_product_master();

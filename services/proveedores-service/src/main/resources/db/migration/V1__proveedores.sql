CREATE TABLE proveedores.supplier (
 id UUID PRIMARY KEY, name VARCHAR(150) NOT NULL, ruc VARCHAR(13) NOT NULL UNIQUE,
 phone VARCHAR(40) NOT NULL DEFAULT '',email VARCHAR(150) NOT NULL DEFAULT '',
 contact VARCHAR(150) NOT NULL DEFAULT '',address VARCHAR(500) NOT NULL DEFAULT '',
 active BOOLEAN NOT NULL DEFAULT TRUE,created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
 updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE proveedores.supplier_product (
 supplier_id UUID NOT NULL REFERENCES proveedores.supplier(id),product_id UUID NOT NULL,
 product_code VARCHAR(40) NOT NULL,product_name VARCHAR(150) NOT NULL,
 external_code VARCHAR(100) NOT NULL DEFAULT '',active BOOLEAN NOT NULL DEFAULT TRUE,
 created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,PRIMARY KEY(supplier_id,product_id)
);
CREATE TABLE proveedores.event (
 id UUID PRIMARY KEY,supplier_id UUID NOT NULL REFERENCES proveedores.supplier(id),
 actor_id UUID NOT NULL,actor_name VARCHAR(120) NOT NULL,action VARCHAR(40) NOT NULL,
 detail JSONB NOT NULL,created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX supplier_name_idx ON proveedores.supplier(lower(name));
CREATE INDEX supplier_product_product_idx ON proveedores.supplier_product(product_id);

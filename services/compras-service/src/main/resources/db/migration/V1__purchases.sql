CREATE TABLE compras.purchase(
 id UUID PRIMARY KEY, number BIGINT GENERATED ALWAYS AS IDENTITY UNIQUE, supplier_id UUID NOT NULL, supplier_name VARCHAR(180) NOT NULL,
 reference VARCHAR(150) NOT NULL DEFAULT '', notes VARCHAR(1000) NOT NULL DEFAULT '', fingerprint VARCHAR(64) NOT NULL,
 state VARCHAR(20) NOT NULL DEFAULT 'PENDIENTE', created_by UUID NOT NULL, created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE compras.line(
 id UUID PRIMARY KEY,purchase_id UUID NOT NULL REFERENCES compras.purchase(id), product_id UUID NOT NULL, product_code VARCHAR(40) NOT NULL,product_name VARCHAR(150) NOT NULL,
 quantity INTEGER NOT NULL CHECK(quantity>0),received INTEGER NOT NULL DEFAULT 0 CHECK(received>=0 AND received<=quantity),unit_cost NUMERIC(19,2) CHECK(unit_cost>=0),pieces_managed BOOLEAN NOT NULL
);
CREATE TABLE compras.receipt(id UUID PRIMARY KEY,purchase_id UUID NOT NULL REFERENCES compras.purchase(id),fingerprint VARCHAR(64) NOT NULL,state VARCHAR(20) NOT NULL DEFAULT 'PENDIENTE',created_by UUID NOT NULL,created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP);
CREATE TABLE compras.receipt_line(id UUID PRIMARY KEY,receipt_id UUID NOT NULL REFERENCES compras.receipt(id),line_id UUID NOT NULL REFERENCES compras.line(id),quantity INTEGER NOT NULL CHECK(quantity BETWEEN 1 AND 200),length_m NUMERIC(14,4),width_cm NUMERIC(14,4),height_cm NUMERIC(14,4),location VARCHAR(100) NOT NULL,state VARCHAR(20) NOT NULL DEFAULT 'PENDIENTE',last_error VARCHAR(500),UNIQUE(receipt_id,line_id));

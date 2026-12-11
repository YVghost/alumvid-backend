CREATE TABLE ajustes.request (
 id UUID PRIMARY KEY,product_id UUID NOT NULL,product_code VARCHAR(40) NOT NULL,product_name VARCHAR(150) NOT NULL,
 kind VARCHAR(25) NOT NULL CHECK(kind IN ('CONTEO_GENERAL','PIEZA_ENCONTRADA','DESCARTE_PIEZA')),
 target_quantity NUMERIC(27,12),snapshot_stock NUMERIC(27,12) NOT NULL,piece_id UUID,
 quantity INTEGER,length_m NUMERIC(14,4),width_cm NUMERIC(14,4),height_cm NUMERIC(14,4),
 location VARCHAR(100) NOT NULL DEFAULT '',reason VARCHAR(500) NOT NULL,fingerprint VARCHAR(64) NOT NULL,
 state VARCHAR(20) NOT NULL DEFAULT 'PENDIENTE' CHECK(state IN ('PENDIENTE','APROBADO','RECHAZADO','APLICADO')),
 requester_id UUID NOT NULL,requester_name VARCHAR(120) NOT NULL,decided_by UUID,decided_by_name VARCHAR(120),
 decision_reason VARCHAR(500),last_error VARCHAR(500),created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
 decided_at TIMESTAMPTZ,applied_at TIMESTAMPTZ
);
CREATE TABLE ajustes.event(id UUID PRIMARY KEY,request_id UUID NOT NULL REFERENCES ajustes.request(id),actor_id UUID NOT NULL,actor_name VARCHAR(120) NOT NULL,action VARCHAR(30) NOT NULL,detail TEXT NOT NULL,created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP);
CREATE INDEX adjustment_state_created_idx ON ajustes.request(state,created_at);

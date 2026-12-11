CREATE TABLE notificaciones.inbox (
 id UUID PRIMARY KEY, event_key VARCHAR(180) NOT NULL, user_id UUID NOT NULL,
 title VARCHAR(160) NOT NULL, body VARCHAR(500) NOT NULL, link VARCHAR(200) NOT NULL DEFAULT '',
 created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP, read_at TIMESTAMPTZ,
 UNIQUE(event_key,user_id)
);
CREATE INDEX inbox_owner_idx ON notificaciones.inbox(user_id,created_at DESC);
CREATE TABLE notificaciones.device (
 id UUID PRIMARY KEY, user_id UUID NOT NULL, session_hash VARCHAR(64) NOT NULL,
 token VARCHAR(4096) NOT NULL UNIQUE, platform VARCHAR(12) NOT NULL CHECK(platform IN ('ANDROID','WEB')),
 updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE notificaciones.delivery (
 id UUID PRIMARY KEY, inbox_id UUID NOT NULL REFERENCES notificaciones.inbox(id), device_id UUID NOT NULL REFERENCES notificaciones.device(id) ON DELETE CASCADE,
 attempts INTEGER NOT NULL DEFAULT 0, state VARCHAR(12) NOT NULL DEFAULT 'PENDIENTE',
 next_attempt TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP, last_error VARCHAR(60), sent_at TIMESTAMPTZ,
 UNIQUE(inbox_id,device_id)
);
CREATE TABLE notificaciones.source_cursor (source VARCHAR(40) PRIMARY KEY, started_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP);
INSERT INTO notificaciones.source_cursor(source) VALUES ('operaciones');

CREATE TABLE notificaciones.projected_event(event_key VARCHAR(180) PRIMARY KEY, projected_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP);

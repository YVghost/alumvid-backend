-- Avisos sin histórico: INFO se borra al revisarse; ACCION sigue hasta resolverse; SEGUIMIENTO
-- conserva una sola tarjeta por pedido/ruta hasta que llega a su estado final y se revisa.
ALTER TABLE notificaciones.inbox ADD COLUMN kind VARCHAR(12) NOT NULL DEFAULT 'INFO' CHECK(kind IN ('INFO','ACCION','SEGUIMIENTO'));
ALTER TABLE notificaciones.inbox ADD COLUMN subject VARCHAR(120);
ALTER TABLE notificaciones.inbox ADD COLUMN action VARCHAR(40);
ALTER TABLE notificaciones.inbox ADD COLUMN resolved BOOLEAN NOT NULL DEFAULT FALSE;
CREATE INDEX inbox_subject_idx ON notificaciones.inbox(subject) WHERE subject IS NOT NULL;
ALTER TABLE notificaciones.delivery DROP CONSTRAINT delivery_inbox_id_fkey;
ALTER TABLE notificaciones.delivery ADD CONSTRAINT delivery_inbox_id_fkey FOREIGN KEY(inbox_id) REFERENCES notificaciones.inbox(id) ON DELETE CASCADE;
-- Quitar la notificación del teléfono cuando el aviso se resuelve o se revisa en otro dispositivo.
CREATE TABLE notificaciones.dismissal(
 id UUID PRIMARY KEY, device_id UUID NOT NULL REFERENCES notificaciones.device(id) ON DELETE CASCADE,
 tag VARCHAR(180) NOT NULL, attempts INTEGER NOT NULL DEFAULT 0,
 created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP, UNIQUE(device_id,tag)
);
-- El histórico anterior ya está registrado en cada módulo.
DELETE FROM notificaciones.inbox WHERE read_at IS NOT NULL;

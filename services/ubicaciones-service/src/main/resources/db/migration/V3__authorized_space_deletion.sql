ALTER TABLE ubicaciones.space ADD COLUMN deleted_at TIMESTAMPTZ;
ALTER TABLE ubicaciones.space DROP CONSTRAINT space_capacity_unit;
ALTER TABLE ubicaciones.space ALTER COLUMN capacity_unit TYPE VARCHAR(40);
CREATE TABLE ubicaciones.deletion_request(id UUID PRIMARY KEY,space_id UUID NOT NULL REFERENCES ubicaciones.space(id),reason VARCHAR(500) NOT NULL,requested_by UUID NOT NULL,requested_name VARCHAR(120) NOT NULL,state VARCHAR(15) NOT NULL DEFAULT 'PENDIENTE',created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,decided_by UUID,decision_reason VARCHAR(500),decided_at TIMESTAMPTZ);
CREATE UNIQUE INDEX pending_space_deletion ON ubicaciones.deletion_request(space_id) WHERE state='PENDIENTE';
CREATE FUNCTION ubicaciones.guard_piece_space() RETURNS trigger LANGUAGE plpgsql AS $$ DECLARE target RECORD; BEGIN
 IF NEW.state NOT IN ('DISPONIBLE','PREPARADO') OR trim(NEW.location)='' THEN RETURN NEW; END IF;
 SELECT active,deleted_at INTO target FROM ubicaciones.space WHERE lower(code)=lower(NEW.location) FOR UPDATE;
 IF FOUND AND (NOT target.active OR target.deleted_at IS NOT NULL) THEN RAISE EXCEPTION 'Ubicacion inactiva o eliminada; selecciona otro espacio' USING ERRCODE='23514'; END IF;
 RETURN NEW; END $$;
CREATE TRIGGER guard_piece_space BEFORE INSERT OR UPDATE OF location,state ON retazos.piece FOR EACH ROW EXECUTE FUNCTION ubicaciones.guard_piece_space();
CREATE FUNCTION ubicaciones.guard_placement_space() RETURNS trigger LANGUAGE plpgsql AS $$ DECLARE target RECORD; BEGIN
 IF NEW.quantity<=0 THEN RETURN NEW; END IF;
 SELECT active,deleted_at INTO target FROM ubicaciones.space WHERE id=NEW.space_id FOR UPDATE;
 IF NOT FOUND OR NOT target.active OR target.deleted_at IS NOT NULL THEN RAISE EXCEPTION 'Ubicacion inactiva o eliminada; selecciona otro espacio' USING ERRCODE='23514'; END IF;
 RETURN NEW; END $$;
CREATE TRIGGER guard_placement_space BEFORE INSERT OR UPDATE ON ubicaciones.placement FOR EACH ROW EXECUTE FUNCTION ubicaciones.guard_placement_space();

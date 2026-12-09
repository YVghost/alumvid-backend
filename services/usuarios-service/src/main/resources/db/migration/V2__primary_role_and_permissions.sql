-- Preserve legacy authorization for review; never infer extra grants.
ALTER TABLE usuarios.app_user ADD COLUMN additional_permissions TEXT NOT NULL DEFAULT '';
ALTER TABLE usuarios.app_user ADD COLUMN legacy_roles TEXT;
ALTER TABLE usuarios.app_user ADD COLUMN authorization_review_required BOOLEAN NOT NULL DEFAULT FALSE;
UPDATE usuarios.app_user SET legacy_roles=roles;
UPDATE usuarios.app_user SET authorization_review_required=roles NOT IN ('ADMINISTRADOR','VENDEDOR','BODEGUERO','CHOFER');
UPDATE usuarios.app_user SET active=FALSE WHERE NOT master AND
  roles !~ '(^|,)(ADMINISTRADOR|VENDEDOR|BODEGUERO|CHOFER)(,|$)';
UPDATE usuarios.app_user SET roles=CASE
  WHEN master OR 'ADMINISTRADOR'=ANY(string_to_array(roles,',')) THEN 'ADMINISTRADOR'
  WHEN 'VENDEDOR'=ANY(string_to_array(roles,',')) THEN 'VENDEDOR'
  WHEN 'BODEGUERO'=ANY(string_to_array(roles,',')) THEN 'BODEGUERO'
  ELSE 'CHOFER' END;
ALTER TABLE usuarios.app_user ADD CONSTRAINT one_primary_role CHECK
 (roles IN ('ADMINISTRADOR','VENDEDOR','BODEGUERO','CHOFER'));

-- Permission diffs can exceed the previous 500 character limit.
ALTER TABLE usuarios.audit_event ALTER COLUMN detail TYPE TEXT;

INSERT INTO usuarios.audit_event(id,actor_id,target_id,action,detail)
 SELECT gen_random_uuid(),NULL,id,'AUTHORIZATION_MIGRATED',
 'Revision requerida. Roles anteriores: '||legacy_roles||'; rol principal limitado: '||roles
 FROM usuarios.app_user WHERE authorization_review_required;

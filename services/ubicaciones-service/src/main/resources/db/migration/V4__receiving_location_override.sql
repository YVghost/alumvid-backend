CREATE OR REPLACE FUNCTION ubicaciones.sync_general_stock() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE assigned NUMERIC; deficit NUMERIC; take_qty NUMERIC; row_item RECORD; target UUID; receiving TEXT;
BEGIN
 IF NEW.pieces_managed THEN
  DELETE FROM ubicaciones.placement WHERE product_id=NEW.id;
  RETURN NEW;
 END IF;
 receiving:=coalesce(nullif(current_setting('alumvid.receiving_location',true),''),NEW.location);
 IF NEW.stock>OLD.stock AND trim(receiving)<>'' THEN
  INSERT INTO ubicaciones.space(code) VALUES(trim(receiving)) ON CONFLICT DO NOTHING;
  SELECT id INTO target FROM ubicaciones.space WHERE lower(code)=lower(trim(receiving));
  INSERT INTO ubicaciones.placement(product_id,space_id,quantity) VALUES(NEW.id,target,NEW.stock-OLD.stock)
   ON CONFLICT(product_id,space_id) DO UPDATE SET quantity=ubicaciones.placement.quantity+EXCLUDED.quantity;
 END IF;
 SELECT COALESCE(SUM(quantity),0) INTO assigned FROM ubicaciones.placement WHERE product_id=NEW.id;
 deficit:=assigned-NEW.stock;
 IF deficit>0 THEN
  FOR row_item IN SELECT p.* FROM ubicaciones.placement p JOIN ubicaciones.space s ON s.id=p.space_id WHERE p.product_id=NEW.id ORDER BY s.code,p.space_id LOOP
   take_qty:=LEAST(deficit,row_item.quantity);
   UPDATE ubicaciones.placement SET quantity=quantity-take_qty WHERE product_id=NEW.id AND space_id=row_item.space_id;
   deficit:=deficit-take_qty;EXIT WHEN deficit<=0;
  END LOOP;
 END IF;
 IF NEW.stock<>OLD.stock THEN
  INSERT INTO ubicaciones.event(product_id,action,actor_name,reason,detail) VALUES(NEW.id,'STOCK_SINCRONIZADO','Inventario','Distribucion sincronizada con el movimiento de stock',jsonb_build_object('before',OLD.stock,'after',NEW.stock));
 END IF;
 RETURN NEW;
END $$;

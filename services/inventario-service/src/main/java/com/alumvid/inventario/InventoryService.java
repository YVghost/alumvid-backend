package com.alumvid.inventario;

import java.math.BigDecimal;
import java.util.*;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
class InventoryService {
    private final InventoryRepository products;
    InventoryService(InventoryRepository products) { this.products=products; }
    private void admin(AuthClient.Identity actor) { if(!actor.has("ADMINISTRADOR")) throw new InventoryError(403,"Solo administradores pueden realizar esta operación"); }
    @Transactional
    public InventoryRepository.Product create(InventoryApi.ProductInput r,AuthClient.Identity actor) {
        if(!actor.can("CATALOG_CREATE"))throw new InventoryError(403,"Sin permiso para crear productos");
        if(!r.active()) throw new InventoryError(400,"Un producto nuevo debe estar activo");
        if(r.unit()!=InventoryRepository.Unit.UNIDAD)throw new InventoryError(400,"Los productos nuevos se registran por piezas o articulos; las magnitudes se calculan desde sus medidas");
        UUID id=UUID.randomUUID();products.insert(id,r);
        var product=products.get(id,false);products.audit(id,actor,"PRODUCT_CREATED",product.toString());return product;
    }
    @Transactional
    public InventoryRepository.Product update(UUID id,InventoryApi.ProductInput r,AuthClient.Identity actor) {
        if(!actor.can("CATALOG_UPDATE"))throw new InventoryError(403,"Sin permiso para editar catalogo");
        var before=products.get(id,true);
        if(before.active()!=r.active() && !actor.can("PRODUCT_DEACTIVATE"))throw new InventoryError(403,"Solo administracion cambia el estado del producto");
        if(!before.code().equals(r.code().trim().toUpperCase(Locale.ROOT))) throw new InventoryError(409,"El código de un producto no se puede cambiar");
        if(before.piecesManaged() && before.unit()!=r.unit()) throw new InventoryError(409,"La unidad de un producto gestionado por piezas no se puede cambiar");
        if(before.unit()!=r.unit() && products.hasMovements(id)) throw new InventoryError(409,"No puedes cambiar la unidad de un producto con movimientos");
        if(!r.active() && before.stock().signum()!=0) throw new InventoryError(409,"El stock debe ser cero antes de desactivar el producto");
        products.update(id,r);var after=products.get(id,false);
        products.audit(id,actor,"PRODUCT_UPDATED","Anterior: "+before+"; Nuevo: "+after);return after;
    }
    @Transactional
    public InventoryRepository.Movement move(UUID id,InventoryApi.MovementInput r,AuthClient.Identity actor) {
        if(!actor.has("ADMINISTRADOR")&&!actor.has("BODEGUERO")) throw new InventoryError(403,"No tienes permisos para registrar movimientos");
        if(r.type()==InventoryRepository.MovementType.AJUSTE) admin(actor);
        // Las salidas se generan solas al preparar o entregar pedidos; aquí solo
        // se registran recepciones de compra (INGRESO) y conteos físicos (AJUSTE).
        if(r.type()==InventoryRepository.MovementType.SALIDA) throw new InventoryError(409,"Las salidas se registran automáticamente al preparar o entregar pedidos");
        var product=products.get(id,true);
        var existing=products.request(id,r.requestId());
        if(existing.isPresent()) {
            var m=existing.get();
            if(m.type()!=r.type() || m.quantity().compareTo(r.quantity())!=0 || !m.reason().equals(r.reason().trim()) || !m.reference().equals(InventoryRepository.text(r.reference())) || !m.actorId().equals(actor.id()) || !m.receivingLocation().equals(InventoryRepository.text(r.location())))
                throw new InventoryError(409,"Este identificador de solicitud ya se usó con otros datos");
            return m;
        }
        if(r.type()==InventoryRepository.MovementType.INGRESO&&(product.unit()!=InventoryRepository.Unit.UNIDAD||r.quantity().stripTrailingZeros().scale()>0))throw new InventoryError(400,"Registra cantidades enteras de articulos; concilia las referencias antiguas antes de recibir material");
        if(r.expectedStock()!=null&&product.stock().compareTo(r.expectedStock())!=0)throw new InventoryError(409,"El stock cambio desde el conteo; verifica de nuevo antes de ajustar");
        if(product.piecesManaged()) throw new InventoryError(409,"Este producto se gestiona por piezas: registra ingresos, cortes y ajustes desde Retazos");
        if(!product.active()) throw new InventoryError(409,"El producto está inactivo");
        if(r.type()!=InventoryRepository.MovementType.AJUSTE && r.quantity().signum()<=0) throw new InventoryError(400,"La cantidad debe ser mayor que cero");
        BigDecimal delta=switch(r.type()) {
            case INGRESO->r.quantity();case SALIDA->r.quantity().negate();case AJUSTE->r.quantity().subtract(product.stock());
        };
        var after=product.stock().add(delta);
        BigDecimal reserved=products.reserved(id);
        if(after.compareTo(reserved)<0) throw new InventoryError(409,"El saldo no puede quedar por debajo del material reservado por pedidos");
        if(after.signum()<0) throw new InventoryError(409,"Stock insuficiente para registrar la salida");
        if(after.precision()-after.scale()>15) throw new InventoryError(400,"El saldo supera la capacidad permitida");
        if(delta.signum()==0) throw new InventoryError(400,"El ajuste no modifica las existencias");
        if(r.location()!=null&&!r.location().isBlank()&&r.type()!=InventoryRepository.MovementType.INGRESO)throw new InventoryError(400,"La ubicacion de recepcion solo corresponde a ingresos");
        products.receivingLocation(r.location());
        products.movement(UUID.randomUUID(),r,product,delta,after,actor);
        return products.request(id,r.requestId()).orElseThrow();
    }
}

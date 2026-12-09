package com.alumvid.pedidos;
import com.fasterxml.jackson.databind.*;
import com.fasterxml.jackson.databind.node.*;
import java.util.*;
import org.springframework.core.MethodParameter;
import org.springframework.http.*;
import org.springframework.http.converter.HttpMessageConverter;
import org.springframework.http.server.*;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.bind.annotation.ControllerAdvice;
import org.springframework.web.servlet.mvc.method.annotation.ResponseBodyAdvice;

/** Cost restriction is enforced in the response contract, not just hidden controls. */
@ControllerAdvice
class FinancialVisibility implements ResponseBodyAdvice<Object> {
    private final ObjectMapper json;
    FinancialVisibility(ObjectMapper json) {this.json=json;}
    public boolean supports(MethodParameter p,Class<? extends HttpMessageConverter<?>> converter) {
        return p.getContainingClass()==PedidosApi.class || p.getContainingClass()==CommercialShipmentsApi.class;
    }
    public Object beforeBodyWrite(Object body,MethodParameter p,MediaType t,Class<? extends HttpMessageConverter<?>> c,ServerHttpRequest q,ServerHttpResponse r) {
        var authentication=SecurityContextHolder.getContext().getAuthentication();
        if(authentication!=null && authentication.getPrincipal() instanceof AuthClient.Identity actor && actor.can("COST_READ"))return body;
        return strip(json.valueToTree(body));
    }
    static JsonNode strip(JsonNode node) {
        if(node instanceof ObjectNode object) {
            for(String key:List.of("unit_price","unitPrice","unit_cost","unitCost","line_total","lineTotal","totalAmount","cost","price","detail"))object.remove(key);
            if(object.has("delivery_mode") || object.has("client_name"))object.remove("total");
            object.properties().forEach(e->strip(e.getValue()));
        } else if(node instanceof ArrayNode array)array.forEach(FinancialVisibility::strip);
        return node;
    }
}

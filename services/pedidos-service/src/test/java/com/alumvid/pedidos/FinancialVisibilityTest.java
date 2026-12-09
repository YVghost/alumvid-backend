package com.alumvid.pedidos;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import static org.junit.jupiter.api.Assertions.*;
class FinancialVisibilityTest {
 @Test void costsAreRemovedButQuantitiesAndPageTotalsRemain() throws Exception {
   var j=new ObjectMapper().readTree("{\"total\":12,\"order\":{\"client_name\":\"QA\",\"total\":100},\"lines\":[{\"quantity\":2,\"unit_price\":50}],\"events\":[{\"detail\":{\"unitPrice\":50}}]}");
   var clean=FinancialVisibility.strip(j);
   assertEquals(12,clean.path("total").asInt());assertFalse(clean.path("order").has("total"));
   assertEquals(2,clean.path("lines").get(0).path("quantity").asInt());
   assertFalse(clean.toString().contains("unit_price"));assertFalse(clean.toString().contains("unitPrice"));
 }
}

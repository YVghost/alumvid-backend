package com.alumvid.pedidos;

import java.math.BigDecimal;
import java.util.*;
import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/pedidos")
class PedidosApi {
    record Line(@NotNull UUID productId,
        @NotNull @DecimalMin(value="0",inclusive=false) @DecimalMax("999999") @Digits(integer=6,fraction=4) BigDecimal quantity,
        @DecimalMin(value="0",inclusive=false) @Digits(integer=6,fraction=4) BigDecimal lengthM,
        @DecimalMin(value="0",inclusive=false) @Digits(integer=6,fraction=4) BigDecimal widthCm,
        @DecimalMin(value="0",inclusive=false) @Digits(integer=6,fraction=4) BigDecimal heightCm,
        @DecimalMin("0") @Digits(integer=6,fraction=4) BigDecimal wasteExtent,
        @NotNull @DecimalMin("0") @Digits(integer=10,fraction=2) BigDecimal unitPrice) {}
    record Check(@NotEmpty @Size(max=50) List<@Valid Line> lines) {}
    enum Delivery { RETIRO, ENTREGA }
    record Create(@NotNull UUID requestId,@Size(max=150) String clientName,
        @NotNull Delivery deliveryMode,@Size(max=500) String deliveryAddress,@Size(max=150) String receiverName,
        @Size(max=1000) String notes,@NotEmpty @Size(max=50) List<@Valid Line> lines,
        @NotNull UUID clientId,@NotNull @AssertTrue Boolean externallyConfirmed,@Size(max=100) String externalInvoiceReference,
        @DecimalMin("-90") @DecimalMax("90") BigDecimal deliveryLatitude,
        @DecimalMin("-180") @DecimalMax("180") BigDecimal deliveryLongitude,
        @com.fasterxml.jackson.annotation.JsonInclude(com.fasterxml.jackson.annotation.JsonInclude.Include.NON_NULL) @Size(max=40) String receiverPhone,
        @com.fasterxml.jackson.annotation.JsonInclude(com.fasterxml.jackson.annotation.JsonInclude.Include.NON_NULL) @Size(max=40) String receiverIdentification,
        @com.fasterxml.jackson.annotation.JsonInclude(com.fasterxml.jackson.annotation.JsonInclude.Include.NON_NULL) java.time.OffsetDateTime pickupAt,
        @com.fasterxml.jackson.annotation.JsonInclude(com.fasterxml.jackson.annotation.JsonInclude.Include.NON_NULL) @Size(max=500) String deliveryReference) {
        Create(UUID requestId,String clientName,Delivery deliveryMode,String deliveryAddress,String receiverName,String notes,List<Line> lines,UUID clientId,Boolean externallyConfirmed,String externalInvoiceReference,BigDecimal deliveryLatitude,BigDecimal deliveryLongitude){this(requestId,clientName,deliveryMode,deliveryAddress,receiverName,notes,lines,clientId,externallyConfirmed,externalInvoiceReference,deliveryLatitude,deliveryLongitude,null,null,null,null);}
        Create(UUID requestId,String clientName,Delivery deliveryMode,String deliveryAddress,String receiverName,String notes,List<Line> lines) {
            this(requestId,clientName,deliveryMode,deliveryAddress,receiverName,notes,lines,null,true,"",null,null);
        }
    }
    record BatchLine(@NotNull UUID lineId,@NotNull @DecimalMin(value="0",inclusive=false) @Digits(integer=6,fraction=4) BigDecimal quantity) {}
    record RemnantMeasurement(@NotNull UUID allocationId,boolean noRemainder,
        @DecimalMin(value="0",inclusive=false) @Digits(integer=6,fraction=4) BigDecimal extent,
        @DecimalMin(value="0",inclusive=false) @Digits(integer=6,fraction=4) BigDecimal heightCm) {}
    record Action(@NotNull UUID requestId,@NotBlank @Size(max=500) String reason,
        @Size(min=1,max=50) List<@Valid BatchLine> lines,@Size(max=150) String receiverName,
        @com.fasterxml.jackson.annotation.JsonInclude(com.fasterxml.jackson.annotation.JsonInclude.Include.NON_NULL) @Size(max=1000) List<@Valid RemnantMeasurement> remnants,
        @com.fasterxml.jackson.annotation.JsonInclude(com.fasterxml.jackson.annotation.JsonInclude.Include.NON_NULL) @Size(max=40) String receiverPhone,
        @com.fasterxml.jackson.annotation.JsonInclude(com.fasterxml.jackson.annotation.JsonInclude.Include.NON_NULL) @Size(max=40) String receiverIdentification) {
        Action(UUID requestId,String reason,List<BatchLine> lines,String receiverName,List<RemnantMeasurement> remnants){this(requestId,reason,lines,receiverName,remnants,null,null);}
        Action(UUID requestId,String reason,List<BatchLine> lines,String receiverName){this(requestId,reason,lines,receiverName,null);}
        Action(UUID requestId,String reason) {this(requestId,reason,null,null);}
    }
    record PickupSchedule(@NotNull UUID requestId,@NotNull java.time.OffsetDateTime pickupAt,@NotBlank @Size(max=500) String reason) {}
    private final PedidosService service;
    PedidosApi(PedidosService service) {this.service=service;}
    @GetMapping("/products") Object products(@RequestParam(defaultValue="") String q,@RequestParam(defaultValue="0") int page,@RequestParam(defaultValue="20") int size) {return service.products(q,page,size);}
    @PostMapping("/availability") Object availability(@Valid @RequestBody Check r) {return service.availability(r.lines());}
    @PostMapping("/orders") Object create(@Valid @RequestBody Create r,@AuthenticationPrincipal AuthClient.Identity actor) {return service.create(r,actor);}
    @GetMapping("/orders") Object list(@RequestParam(defaultValue="") String state,@RequestParam(defaultValue="") String q,@RequestParam(defaultValue="0") int page,@RequestParam(defaultValue="20") int size) {return service.list(state,q,page,size);}
    @GetMapping("/orders/{id}") Object get(@PathVariable UUID id,@AuthenticationPrincipal AuthClient.Identity actor) {return service.getAuthorized(id,actor);}
    @PostMapping("/orders/{id}/preparation-preview") Object preparationPreview(@PathVariable UUID id,@Valid @RequestBody Action r,@AuthenticationPrincipal AuthClient.Identity actor){return service.preparationPreview(id,r,actor);}
    @PostMapping("/orders/{id}/schedule-pickup") Object schedulePickup(@PathVariable UUID id,@Valid @RequestBody PickupSchedule r,@AuthenticationPrincipal AuthClient.Identity actor){return service.schedulePickup(id,r,actor);}
    @PostMapping("/orders/{id}/{action:confirm|retry|start-preparation|prepare|delay|resume|cancel|dispatch|deliver|receive-return}") Object action(@PathVariable UUID id,@PathVariable String action,@Valid @RequestBody Action r,@AuthenticationPrincipal AuthClient.Identity actor) {return service.action(id,action,r,actor);}
}

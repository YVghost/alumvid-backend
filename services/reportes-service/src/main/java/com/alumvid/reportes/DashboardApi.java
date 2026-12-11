package com.alumvid.reportes;
import java.time.LocalDate;
import java.util.*;
import org.springframework.web.bind.annotation.*;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.http.*;

@RestController
@RequestMapping({"/api/reportes/dashboards","/api/pedidos/dashboards"})
class DashboardApi {
    private final DashboardService service;
    DashboardApi(DashboardService service){this.service=service;}
    private void requireAdmin(ApiSupport.Identity actor){if(actor==null||!actor.roles().contains("ADMINISTRADOR")||!actor.can("DASHBOARD_READ"))throw new ApiSupport.Failure(403,"Dashboards exclusivos de administradores");}
    @GetMapping
    Object get(@RequestParam(required=false) LocalDate from,@RequestParam(required=false) LocalDate to,@RequestParam(defaultValue="") String category,@RequestParam(defaultValue="") String q,@RequestParam(defaultValue="") String supplier,@RequestParam(defaultValue="") String space,@RequestParam(defaultValue="") String client,@RequestParam(defaultValue="") String driver,@RequestParam(defaultValue="") String state,@AuthenticationPrincipal ApiSupport.Identity actor){requireAdmin(actor);return service.load(new DashboardService.Filters(from,to,category,q,supplier,space,client,driver,state));}
    @GetMapping("/records/{kind}")
    Object records(@PathVariable String kind,@RequestParam(defaultValue="0") int page,@RequestParam(required=false) LocalDate from,@RequestParam(required=false) LocalDate to,@RequestParam(defaultValue="") String category,@RequestParam(defaultValue="") String q,@RequestParam(defaultValue="") String supplier,@RequestParam(defaultValue="") String space,@RequestParam(defaultValue="") String client,@RequestParam(defaultValue="") String driver,@RequestParam(defaultValue="") String state,@AuthenticationPrincipal ApiSupport.Identity actor){requireAdmin(actor);return service.records(new DashboardService.Filters(from,to,category,q,supplier,space,client,driver,state),kind,page);}
    @GetMapping("/export/{format}")
    ResponseEntity<byte[]> export(@PathVariable String format,@RequestParam(required=false) LocalDate from,@RequestParam(required=false) LocalDate to,@RequestParam(defaultValue="") String category,@RequestParam(defaultValue="") String q,@RequestParam(defaultValue="") String supplier,@RequestParam(defaultValue="") String space,@RequestParam(defaultValue="") String client,@RequestParam(defaultValue="") String driver,@RequestParam(defaultValue="") String state,@RequestParam(defaultValue="general") String section,@AuthenticationPrincipal ApiSupport.Identity actor){
        requireAdmin(actor);if(!Set.of("xlsx","pdf").contains(format))throw new ApiSupport.Failure(400,"Formato no admitido");
        var data=service.load(new DashboardService.Filters(from,to,category,q,supplier,space,client,driver,state));
        return ResponseEntity.ok().header("Cache-Control","no-store").header("Content-Disposition","attachment; filename=alumvid-"+section+"."+format).contentType(MediaType.parseMediaType(format.equals("pdf")?"application/pdf":"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet")).body(DashboardExport.render(data,section,format));
    }
}

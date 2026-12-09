package com.alumvid.usuarios;

import jakarta.validation.Valid;
import jakarta.validation.constraints.*;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.*;

@RestController
@RequestMapping({"/api", "/api/v1"})
public class Api {

    private final UserService service;
    private final Users users;

    public Api(UserService service, Users users) {
        this.service = service;
        this.users = users;
    }

    public record Credentials(
        String identification,
        String email,
        @NotBlank @Size(max = 72) String password
    ) {
        public String identifier() {
            if (identification != null && !identification.isBlank()) return identification;
            if (email != null && !email.isBlank()) return email;
            throw new ApiError(400, "Debes proporcionar identificación o correo electrónico");
        }
    }

    public record PasswordChange(
        @NotBlank @Size(max = 72) String currentPassword,
        @NotBlank @Size(min = 12, max = 72) String newPassword
    ) {}

    public record Create(
        @NotBlank @Size(max = 13) String identification,
        String email,
        String telefono,
        @NotBlank @Size(max = 120) String fullName,
        @NotEmpty @Size(min=1,max=1) Set<Users.@NotNull Role> roles,
        @NotBlank @Size(min = 12, max = 72) String temporaryPassword,
        @Size(max=64) Set<@NotBlank String> additionalPermissions
    ) {
        public Create(String identification,String email,String telefono,String fullName,Set<Users.Role> roles,String temporaryPassword) {
            this(identification,email,telefono,fullName,roles,temporaryPassword,Set.of());
        }
    }

    public record Update(
        @NotBlank @Size(max = 120) String fullName,
        String email,
        String telefono,
        @NotEmpty @Size(min=1,max=1) Set<Users.@NotNull Role> roles,
        @NotNull Boolean active,
        @Size(max=64) Set<@NotBlank String> additionalPermissions
    ) {
        public Update(String fullName,String email,String telefono,Set<Users.Role> roles,Boolean active) {
            this(fullName,email,telefono,roles,active,Set.of());
        }
    }

    public record Reset(
        @NotBlank @Size(min = 12, max = 72) String temporaryPassword
    ) {}

    @PostMapping("/auth/login")
    public UserService.Login login(@Valid @RequestBody Credentials r) {
        return service.login(r.identifier(), r.password());
    }

    @GetMapping("/auth/me")
    public Users.View me(@AuthenticationPrincipal Users.User u) {
        if (u == null) throw new ApiError(401, "No autenticado");
        return u.view();
    }

    @PostMapping("/auth/password")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void password(@AuthenticationPrincipal Users.User u, @Valid @RequestBody PasswordChange r) {
        if (u == null) throw new ApiError(401, "No autenticado");
        service.changePassword(u, r.currentPassword(), r.newPassword());
    }

    @PostMapping("/auth/logout")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void logout(@RequestHeader(value = "Authorization", required = false) String authorization) {
        if (authorization != null && authorization.startsWith("Bearer ")) {
            String token = authorization.substring(7).trim();
            users.db().update("DELETE FROM usuarios.auth_session WHERE token_hash = ?", Security.hash(token));
        }
    }

    @GetMapping("/admin/users")
    public List<Users.View> listUsers(@AuthenticationPrincipal Users.User u) {
        if (u == null || !u.master()) throw new ApiError(403, "Solo el administrador principal gestiona usuarios");
        return users.list();
    }

    @PostMapping("/admin/users")
    @ResponseStatus(HttpStatus.CREATED)
    public Users.View createUser(@AuthenticationPrincipal Users.User u, @Valid @RequestBody Create r) {
        if (u == null) throw new ApiError(401, "No autenticado");
        return service.create(u, r);
    }

    @PutMapping("/admin/users/{id}")
    public Users.View updateUser(@AuthenticationPrincipal Users.User u, @PathVariable UUID id, @Valid @RequestBody Update r) {
        if (u == null) throw new ApiError(401, "No autenticado");
        return service.update(u, id, r);
    }

    @PostMapping("/admin/users/{id}/password")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void resetPassword(@AuthenticationPrincipal Users.User u, @PathVariable UUID id, @Valid @RequestBody Reset r) {
        if (u == null) throw new ApiError(401, "No autenticado");
        service.reset(u, id, r.temporaryPassword());
    }

    @DeleteMapping("/admin/users/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteUser(@AuthenticationPrincipal Users.User u, @PathVariable UUID id) {
        if (u == null) throw new ApiError(401, "No autenticado");
        service.delete(u, id);
    }

    @GetMapping("/admin/audit")
    public List<Map<String, Object>> audit(@AuthenticationPrincipal Users.User u) {
        if (u == null) throw new ApiError(401, "No autenticado");
        if (!u.admin()) throw new ApiError(403, "Solo administradores pueden consultar la auditoría");
        return users.db().queryForList(
            "SELECT e.id, e.action, e.detail, e.occurred_at, a.identification AS actor, t.identification AS target " +
            "FROM usuarios.audit_event e " +
            "LEFT JOIN usuarios.app_user a ON a.id = e.actor_id " +
            "LEFT JOIN usuarios.app_user t ON t.id = e.target_id " +
            "ORDER BY e.occurred_at DESC LIMIT 200"
        );
    }

    public record DriverView(UUID id,String fullName,String email,String telefono,boolean active,boolean mustChangePassword) {
        static DriverView from(Users.View u) {return new DriverView(u.id(),u.fullName(),u.email(),u.telefono(),u.active(),u.mustChangePassword());}
    }
    @GetMapping("/choferes")
    public List<DriverView> listDrivers(@AuthenticationPrincipal Users.User actor) {
        if(actor==null)throw new ApiError(401,"Debes iniciar sesion");
        var grants=actor.view().permissions();
        if(grants.contains("ROUTE_READ_ALL")||grants.contains("GPS_READ_ALL"))return service.listarChoferes().stream().map(DriverView::from).toList();
        if(grants.contains("ROUTE_OWN_READ"))return service.listarChoferes().stream().filter(u->u.id().equals(actor.id())).map(DriverView::from).toList();
        throw new ApiError(403,"Sin permiso para consultar choferes");
    }
}

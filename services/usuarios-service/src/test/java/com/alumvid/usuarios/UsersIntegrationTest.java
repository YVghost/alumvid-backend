package com.alumvid.usuarios;

import java.util.*;
import org.junit.jupiter.api.*;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.core.env.Environment;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.transaction.annotation.Transactional;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.*;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.*;
import static org.junit.jupiter.api.Assertions.*;

/** Ejecutar contra la base local recien inicializada. Cada prueba revierte sus cambios. */
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
class UsersIntegrationTest {
    @Autowired MockMvc mvc;
    @Autowired Users users;
    @Autowired UserService service;
    @Autowired Environment env;
    Users.User master;
    String masterToken;
    static final String TEMP = "Temporal-2026-segura";
    static final String FINAL = "Definitiva-2026-segura";

    @BeforeEach void ready() {
        master = users.byIdentification(env.getProperty("app.master.identification")).orElseThrow();
        service.changePassword(master, env.getProperty("app.master.password"), FINAL);
        master = users.byId(master.id());
        masterToken = service.login(master.identification(), FINAL).accessToken();
    }

    /** Cédula sintética válida (provincia 17, dígito verificador correcto). */
    static String cedulaAleatoria() {
        var r = new java.util.Random();
        String base = "17" + r.nextInt(6) + String.format("%06d", r.nextInt(1_000_000));
        for (int d = 0; d < 10; d++) {
            if (IdentificacionEcuador.analizar(base + d).valida()) return base + d;
        }
        throw new IllegalStateException();
    }

    Users.User employee(Set<Users.Role> roles) {
        String idStr = cedulaAleatoria();
        return users.byId(service.create(master, new Api.Create(idStr, idStr + "@alumvid.com", "0991234567", "Empleado de prueba", roles, TEMP)).id());
    }

    String permanentToken(Users.User u) {
        service.changePassword(u, TEMP, FINAL);
        return service.login(u.identification(), FINAL).accessToken();
    }

    @Test void requiresAuthenticationAndAdminRole() throws Exception {
        mvc.perform(get("/api/admin/users")).andExpect(status().isUnauthorized());
        var u = employee(Set.of(Users.Role.VENDEDOR));
        mvc.perform(get("/api/admin/users").header("Authorization", "Bearer " + permanentToken(u))).andExpect(status().isForbidden());
    }

    @Test void temporaryPasswordBlocksBusinessAccessAndChangeRevokesSession() throws Exception {
        var u = employee(Set.of(Users.Role.ADMINISTRADOR));
        String token = service.login(u.identification(), TEMP).accessToken();
        mvc.perform(get("/api/auth/me").header("Authorization", "Bearer " + token)).andExpect(status().isOk()).andExpect(jsonPath("$.mustChangePassword").value(true));
        mvc.perform(get("/api/admin/users").header("Authorization", "Bearer " + token)).andExpect(status().isForbidden());
        mvc.perform(post("/api/auth/password").header("Authorization", "Bearer " + token).contentType("application/json")
            .content("{\"currentPassword\":\"" + TEMP + "\",\"newPassword\":\"" + FINAL + "\"}")).andExpect(status().isNoContent());
        mvc.perform(get("/api/auth/me").header("Authorization", "Bearer " + token)).andExpect(status().isUnauthorized());
        assertFalse(users.byId(u.id()).mustChangePassword());
    }

    @Test void onlyMasterCanManageEvenOperationalAccounts() throws Exception {
        var delegate=employee(Set.of(Users.Role.ADMINISTRADOR));
        var target=employee(Set.of(Users.Role.VENDEDOR));
        String token=permanentToken(delegate);
        mvc.perform(put("/api/admin/users/"+target.id()).header("Authorization","Bearer "+token)
            .contentType("application/json").content("{\"fullName\":\"Empleado\",\"roles\":[\"VENDEDOR\"],\"active\":true}"))
            .andExpect(status().isForbidden());
        mvc.perform(delete("/api/admin/users/"+master.id()).header("Authorization","Bearer "+token)).andExpect(status().isForbidden());
        mvc.perform(get("/api/admin/users").header("Authorization","Bearer "+token)).andExpect(status().isForbidden());
    }
    @Test void deactivationPreservesUserAndAuditAndRevokesSession() throws Exception {
        var u = employee(Set.of(Users.Role.CHOFER));
        String token = permanentToken(u);
        service.update(master, u.id(), new Api.Update(u.fullName(), u.email(), u.telefono(), u.roles(), false));
        mvc.perform(get("/api/auth/me").header("Authorization", "Bearer " + token)).andExpect(status().isUnauthorized());
        assertFalse(users.byId(u.id()).active());
        assertTrue(users.db().queryForObject("SELECT count(*) FROM usuarios.audit_event WHERE target_id=?", Integer.class, u.id()) >= 3);
        assertThrows(ApiError.class, () -> service.login(u.identification(), FINAL));
    }

    @Test void principalCannotBeDeactivatedOrLoseAdministratorRole() {
        assertEquals(409, assertThrows(ApiError.class, () -> service.update(master, master.id(), new Api.Update(master.fullName(), master.email(), master.telefono(), master.roles(), false))).status());
        assertEquals(409, assertThrows(ApiError.class, () -> service.update(master, master.id(), new Api.Update(master.fullName(), master.email(), master.telefono(), Set.of(Users.Role.CHOFER), true))).status());
    }

    @Test void permissionsChangeOnExistingSessionButPasswordResetRevokesIt() throws Exception {
        var u = employee(Set.of(Users.Role.VENDEDOR));
        String token = permanentToken(u);
        service.update(master, u.id(), new Api.Update(u.fullName(), u.email(), u.telefono(), Set.of(Users.Role.VENDEDOR), true,Set.of("ROUTE_EXECUTE","ROUTE_OWN_READ")));
        mvc.perform(get("/api/auth/me").header("Authorization", "Bearer " + token)).andExpect(status().isOk()).andExpect(jsonPath("$.permissions").value(org.hamcrest.Matchers.hasItem("ROUTE_EXECUTE")));
        String newToken = service.login(u.identification(), FINAL).accessToken();
        service.reset(master, u.id(), TEMP);
        mvc.perform(get("/api/auth/me").header("Authorization", "Bearer " + newToken)).andExpect(status().isUnauthorized());
        assertTrue(service.login(u.identification(), TEMP).user().mustChangePassword());
    }

    @Test void validatesInputAndRejectsDuplicateIdentification() throws Exception {
        var duplicate = employee(Set.of(Users.Role.VENDEDOR));
        mvc.perform(post("/api/admin/users").header("Authorization", "Bearer " + masterToken).contentType("application/json")
            .content("{\"identification\":\"123\",\"fullName\":\"Usuario\",\"roles\":[],\"temporaryPassword\":\"corta\"}"))
            .andExpect(status().isBadRequest());
        mvc.perform(post("/api/admin/users").header("Authorization", "Bearer " + masterToken).contentType("application/json")
            .content("{\"identification\":\"" + duplicate.identification() + "\",\"fullName\":\"Usuario\",\"roles\":[\"VENDEDOR\"],\"temporaryPassword\":\"" + TEMP + "\" }"))
            .andExpect(status().isConflict());
    }

    @Test void deleteEndpointDeactivatesPreservesHistoryAndRevokesSession() throws Exception {
        var target = employee(Set.of(Users.Role.VENDEDOR));
        String token = permanentToken(target);
        long events = users.db().queryForObject("SELECT count(*) FROM usuarios.audit_event WHERE target_id = ?", Long.class, target.id());
        mvc.perform(delete("/api/admin/users/" + target.id()).header("Authorization", "Bearer " + masterToken))
            .andExpect(status().isNoContent());
        assertFalse(users.byId(target.id()).active());
        assertEquals(target.identification(), users.byId(target.id()).identification());
        assertTrue(users.db().queryForObject("SELECT count(*) FROM usuarios.audit_event WHERE target_id = ?", Long.class, target.id()) > events);
        mvc.perform(get("/api/auth/me").header("Authorization", "Bearer " + token)).andExpect(status().isUnauthorized());
    }

    @Test void delegateDeactivatesOperationalUsersButNotAdmins() throws Exception {
        var delegate = employee(Set.of(Users.Role.ADMINISTRADOR));
        String token = permanentToken(delegate);
        var target = employee(Set.of(Users.Role.VENDEDOR));
        mvc.perform(delete("/api/admin/users/" + target.id()).header("Authorization", "Bearer " + token))
            .andExpect(status().isForbidden());
        assertTrue(users.byId(target.id()).active());
        var otherAdmin = employee(Set.of(Users.Role.ADMINISTRADOR));
        mvc.perform(delete("/api/admin/users/" + otherAdmin.id()).header("Authorization", "Bearer " + token))
            .andExpect(status().isForbidden());
        assertTrue(users.byId(otherAdmin.id()).active());
    }
    @Test void allAdditionalGroupsCanBeAuditedAndRevokedWithoutEndingSession() throws Exception {
        var u=employee(Set.of(Users.Role.VENDEDOR));
        String token=permanentToken(u);
        var extra=new TreeSet<String>();AuthorizationPolicy.GROUPS.values().forEach(extra::addAll);
        var updated=service.update(master,u.id(),new Api.Update(u.fullName(),u.email(),u.telefono(),u.roles(),true,extra));
        assertEquals(extra,updated.additionalPermissions());assertTrue(updated.permissions().contains("ROUTE_EXECUTE"));
        service.update(master,u.id(),new Api.Update(u.fullName(),u.email(),u.telefono(),u.roles(),true,Set.of()));
        mvc.perform(get("/api/auth/me").header("Authorization","Bearer "+token)).andExpect(status().isOk())
          .andExpect(jsonPath("$.permissions").value(org.hamcrest.Matchers.not(org.hamcrest.Matchers.hasItem("ROUTE_EXECUTE"))));
        assertTrue(users.db().queryForObject("SELECT count(*) FROM usuarios.audit_event WHERE target_id=? AND action='ACCESS_UPDATED'",Long.class,u.id())>=2);
    }

    @Test void driverDirectoryIsScopedAndDoesNotExposeAuthorizationOrIdentification() throws Exception {
        var driver=employee(Set.of(Users.Role.CHOFER));String token=permanentToken(driver);
        mvc.perform(get("/api/choferes").header("Authorization","Bearer "+token)).andExpect(status().isOk())
          .andExpect(jsonPath("$.length()").value(1)).andExpect(jsonPath("$[0].id").value(driver.id().toString()))
          .andExpect(jsonPath("$[0].identification").doesNotExist()).andExpect(jsonPath("$[0].permissions").doesNotExist());
    }

    @Test void creatingSellerWithDrivingExtraKeepsOneRoleAndAuditsGrants() {
        String identification=cedulaAleatoria();
        var user=service.create(master,new Api.Create(identification,identification+"@qa.test","0991234567","QA driving seller",Set.of(Users.Role.VENDEDOR),TEMP,Set.of("ROUTE_EXECUTE","ROUTE_OWN_READ")));
        assertEquals(Set.of(Users.Role.VENDEDOR),user.roles());
        assertTrue(user.permissions().contains("ROUTE_EXECUTE"));assertFalse(user.permissions().contains("USERS_MANAGE"));
        String detail=users.db().queryForObject("SELECT detail FROM usuarios.audit_event WHERE target_id=? AND action='USER_CREATED'",String.class,user.id());
        assertTrue(detail.contains("ROUTE_EXECUTE"));
    }

}

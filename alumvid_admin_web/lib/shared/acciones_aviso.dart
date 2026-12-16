import '../services/api_negocio.dart';
import '../services/push_service.dart';

/// Una acción que se puede tomar directamente sobre un aviso.
class OpcionAviso {
  const OpcionAviso(this.id, this.texto, {this.pideMotivo = false});

  /// `aprobar`, `rechazar` o `aplicar`.
  final String id;
  final String texto;

  /// Aprobar y rechazar exigen escribir el motivo (queda en el registro del módulo).
  final bool pideMotivo;
}

/// Acciones de los avisos que requieren respuesta. Sin dependencias de interfaz:
/// la usan la bandeja, la web y la barra de notificaciones del teléfono (incluso en segundo plano).
class AccionesAviso {
  static const _decidir = [
    OpcionAviso('aprobar', 'Aprobar', pideMotivo: true),
    OpcionAviso('rechazar', 'Rechazar', pideMotivo: true),
  ];

  static List<OpcionAviso> opciones(AvisoPush a) {
    if (!a.requiereAccion || a.idSujeto == null) return const [];
    return switch (a.accion) {
      'AJUSTE_DECIDIR' || 'ESPACIO_DECIDIR' => _decidir,
      'AJUSTE_APLICAR' => const [
        OpcionAviso('aplicar', 'Aplicar al inventario'),
      ],
      'RECEPCION_APLICAR' => const [
        OpcionAviso('aplicar', 'Aplicar recepción'),
      ],
      _ => const [], // Stock bajo: se resuelve reponiendo, no con un botón.
    };
  }

  /// Ejecuta la acción y devuelve el mensaje de éxito; lanza un error legible si no se pudo.
  static Future<String> ejecutar(
    AvisoPush a,
    String opcion, {
    String? motivo,
  }) async {
    final id = a.idSujeto;
    final razon = motivo?.trim() ?? '';
    final opcionValida = opciones(a).where((o) => o.id == opcion).firstOrNull;
    if (id == null || opcionValida == null) {
      throw StateError('Esta acción ya no está disponible.');
    }
    if (opcionValida.pideMotivo && razon.isEmpty) {
      throw StateError('Escribe el motivo para continuar.');
    }
    if (razon.length > 500) {
      throw StateError('El motivo admite hasta 500 caracteres.');
    }
    switch (a.accion) {
      case 'AJUSTE_DECIDIR':
        await Api.post(
          '/api/ajustes/requests/$id/${opcion == 'aprobar' ? 'approve' : 'reject'}',
          {'reason': razon},
        );
        if (opcion == 'rechazar') return 'Ajuste rechazado';
        // Igual que en el módulo: aprobar también aplica el cambio al inventario.
        final r = await Api.post('/api/ajustes/requests/$id/apply', {});
        return r is Map && r['last_error'] != null
            ? 'Ajuste aprobado; quedó pendiente de aplicar: ${r['last_error']}'
            : 'Ajuste aprobado y aplicado al inventario';
      case 'AJUSTE_APLICAR':
        final r = await Api.post('/api/ajustes/requests/$id/apply', {});
        if (r is Map && r['last_error'] != null) {
          throw StateError('No se pudo aplicar: ${r['last_error']}');
        }
        return 'Ajuste aplicado al inventario';
      case 'ESPACIO_DECIDIR':
        await Api.post(
          '/api/ubicaciones/deletion-requests/$id/${opcion == 'aprobar' ? 'approve' : 'reject'}',
          {'reason': razon},
        );
        return opcion == 'aprobar'
            ? 'Eliminación de espacio aprobada'
            : 'Eliminación de espacio rechazada';
      case 'RECEPCION_APLICAR':
        final r = await Api.post('/api/compras/receipts/$id/apply', {});
        if (r is Map && r['state'] != 'APLICADO') {
          final errores = ((r['lines'] as List?) ?? const [])
              .where((l) => l['state'] != 'APLICADO')
              .map((l) => l['last_error'] ?? 'sin confirmar')
              .join('; ');
          throw StateError('La recepción quedó pendiente: $errores');
        }
        return 'Material ingresado al inventario';
      default:
        throw StateError('Esta acción ya no está disponible.');
    }
  }
}

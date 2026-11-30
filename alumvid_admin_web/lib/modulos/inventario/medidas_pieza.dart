import '../../shared/ui.dart';

/// Cálculos de medida de piezas, iguales a los del servicio de retazos
/// (`RetazosService.summary` y `MaterialMath`):
///
/// * Vidrio: medida = ancho (cm) × alto (cm) = área en cm².
///   Referencia = ancho completo × alto completo de la plancha.
/// * Aluminio: medida = largo (m). Referencia = largo del perfil completo.
/// * Porcentaje = medida × 100 / referencia.
/// * Equivalencia = medida / referencia (unidades completas).
class FormatoMaterial {
  const FormatoMaterial({
    required this.vidrio,
    this.largoM,
    this.anchoCm,
    this.altoCm,
  });

  factory FormatoMaterial.desde(Map<String, dynamic>? r) => FormatoMaterial(
    vidrio: r?['kind'] == 'VIDRIO',
    largoM: aNumONulo(r?['fullLengthM']),
    anchoCm: aNumONulo(r?['fullWidthCm']),
    altoCm: aNumONulo(r?['fullHeightCm']),
  );

  final bool vidrio;
  final double? largoM, anchoCm, altoCm;

  /// "Plancha" para vidrio, "perfil" para aluminio.
  String get unidad => vidrio ? 'plancha' : 'perfil';
  String get unidadPlural => vidrio ? 'planchas' : 'perfiles';
  String get completas => vidrio ? 'Planchas completas' : 'Perfiles completos';

  /// Medida de referencia de una unidad completa (cm² o m).
  double get referencia =>
      vidrio ? (anchoCm ?? 0) * (altoCm ?? 0) : (largoM ?? 0);

  String get medidaCompleta => medidas(largoM, anchoCm, altoCm);

  /// Medida de una pieza en la misma magnitud que [referencia].
  double medidaDe(Map<String, dynamic> pz) {
    final l = aNumONulo(pz['lengthM']);
    if (l != null && l > 0) return l;
    final area = aNumONulo(pz['areaCm2']);
    if (area != null) return area;
    return (aNumONulo(pz['widthCm']) ?? 0) * (aNumONulo(pz['heightCm']) ?? 0);
  }

  double porcentajeDe(Map<String, dynamic> pz) {
    final p =
        aNumONulo(pz['percentage']) ?? aNumONulo(pz['percentagePerPiece']);
    if (p != null) return p;
    return referencia <= 0 ? 0 : medidaDe(pz) * 100 / referencia;
  }

  /// Texto de la medida total: área (vidrio) o longitud (aluminio).
  String cantidad(double medida) =>
      vidrio ? fmtArea(medida) : '${fmtNum(medida)} m';

  /// Explicación del cálculo para una pieza concreta.
  String formula(Map<String, dynamic> pz) {
    final pct = fmtNum(porcentajeDe(pz));
    if (vidrio) {
      final w = fmtNum(aNum(pz['widthCm'])), h = fmtNum(aNum(pz['heightCm']));
      return '$w cm × $h cm = ${fmtNum(medidaDe(pz))} cm² · '
          '${fmtNum(medidaDe(pz))} ÷ ${fmtNum(referencia)} cm² de la plancha = $pct %';
    }
    return '${fmtNum(medidaDe(pz))} m ÷ ${fmtNum(referencia)} m del perfil = $pct %';
  }
}

/// Área en m² con su equivalente en cm² (1 m² = 10 000 cm²).
String fmtArea(double cm2) => '${fmtNum(cm2 / 10000)} m² (${fmtNum(cm2)} cm²)';

/// Clave para agrupar piezas iguales (misma medida y ubicación).
String claveGrupo(Map<String, dynamic> pz) => [
  aNumONulo(pz['lengthM']),
  aNumONulo(pz['widthCm']),
  aNumONulo(pz['heightCm']),
  aTexto(pz['location']),
].join('|');

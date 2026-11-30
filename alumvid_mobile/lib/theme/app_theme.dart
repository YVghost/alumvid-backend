import 'package:alumvid_admin_web/shared/tema.dart';
import 'package:flutter/material.dart';

export 'package:alumvid_admin_web/shared/tema.dart';

/// Tema de la app móvil: el mismo del panel web (paquete compartido).
class AppTheme {
  static ThemeData get dark => TemaAlumVid.oscuro;
  static ThemeData get light => TemaAlumVid.claro;
}

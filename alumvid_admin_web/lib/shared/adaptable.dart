import 'package:flutter/material.dart';

import 'tema.dart';

/// Ancho a partir del cual se usa el diseño de escritorio.
const double anchoEscritorio = 900;

bool esEscritorio(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= anchoEscritorio;

/// Abre una pantalla de detalle o formulario:
/// en teléfono como página completa; en escritorio como panel lateral derecho.
/// En ambos casos `Navigator.pop(context, resultado)` la cierra y devuelve el resultado.
Future<T?> abrirPanel<T>(
  BuildContext context,
  WidgetBuilder builder, {
  double ancho = 600,
}) {
  if (!esEscritorio(context)) {
    return Navigator.of(context).push<T>(MaterialPageRoute(builder: builder));
  }
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cerrar',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, _, _) => Align(
      alignment: Alignment.centerRight,
      child: Theme(
        data: Theme.of(context),
        child: Material(
          color: AppColors.background,
          elevation: 12,
          child: SizedBox(
            width: ancho,
            height: double.infinity,
            child: builder(ctx),
          ),
        ),
      ),
    ),
    transitionBuilder: (ctx, anim, _, child) => SlideTransition(
      position: Tween(
        begin: const Offset(1, 0),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
      child: child,
    ),
  );
}

/// Envuelve un módulo con el tema común (lo usa el panel web, que tiene su propio tema).
class ConTemaAlumVid extends StatelessWidget {
  const ConTemaAlumVid({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Theme(data: Theme.of(context), child: child);
}

/// Contenido centrado con ancho máximo legible en pantallas grandes.
class AnchoLegible extends StatelessWidget {
  const AnchoLegible({super.key, required this.child, this.max = 1100});
  final Widget child;
  final double max;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: max),
      child: child,
    ),
  );
}

/// Marca que un contenedor (el menú web o las pestañas de Inventario) ya
/// muestra el título del módulo, para no repetirlo en la cabecera interna.
class CabeceraExterna extends InheritedWidget {
  const CabeceraExterna({super.key, required super.child});

  static bool presente(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CabeceraExterna>() != null;

  @override
  bool updateShouldNotify(CabeceraExterna oldWidget) => false;
}

/// Cabecera de un módulo. Si otro contenedor ya muestra el título, solo
/// conserva acciones y pestañas; si no hay ninguna, no ocupa espacio.
PreferredSizeWidget? barraModulo(
  BuildContext context, {
  required String titulo,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
}) {
  if (!CabeceraExterna.presente(context)) {
    return AppBar(title: Text(titulo), actions: actions, bottom: bottom);
  }
  final conAcciones = actions != null && actions.isNotEmpty;
  if (!conAcciones && bottom == null) return null;
  return AppBar(
    automaticallyImplyLeading: false,
    toolbarHeight: conAcciones ? 48 : 0,
    actions: actions,
    bottom: bottom,
  );
}

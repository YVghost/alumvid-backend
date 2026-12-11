# Inventario ficticio para pruebas

Quince referencias con codigos cortos: V01-V06 (vidrios), A01-A04 (aluminio),
E01-E05 (accesorios). Las medidas de referencia son 183 x 244 cm y 6.40 m.
Hay unidades completas, medios perfiles, cuartos de perfil y retazos rectangulares.
Los codigos, nombres comerciales, proveedores, placas y cantidades son de muestra.

Las fotos son generales: no representan el color, espesor o modelo exacto del SKU.
Las atribuciones, licencias y fuentes estan en fotos-creditos.json. Las versiones
incluidas fueron redimensionadas a un maximo de 800 px y convertidas a PNG.

La carga registra las existencias mediante Compras y sus APIs propietarias de stock;
conserva proveedor y recepciones parciales en el historial. No genera ventas,
coordenadas GPS ni ubicaciones falsas de la bodega real. El punto de retorno
configurado se conserva, al igual que los usuarios y sus dispositivos registrados.

El reemplazo se ejecuta exclusivamente en la VPS con
scripts/production/load-short-demo.py --replace-production y la variable
ALUMVID_DEMO_RESET_RESOURCE con el UUID exacto de AlumVid. Primero valida un pg_dump,
conserva el esquema usuarios completo y las migraciones; luego sustituye los datos
de prueba de negocio. No utiliza CASCADE ni toca Asset Management.
El progreso se conserva privadamente para reanudar sin duplicar recepciones.

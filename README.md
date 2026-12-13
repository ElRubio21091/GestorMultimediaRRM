# gestor_multimedia_rrm

Galería privada personal para Android (imágenes, vídeos y GIF) con etiquetas, filtros y cómics. Todo se guarda en el almacenamiento privado de la app: sin servidor, sin cuenta y sin aparecer en la galería del sistema.

## Cómics

Un cómic es una colección ordenada de imágenes y GIF que ya están en la app. No duplica archivos: las páginas siguen guardadas una sola vez y se ocultan de la galería general mientras pertenecen a un cómic. Incluye lista con portada, editor con orden y etiquetas por página, lector a pantalla completa con zoom y GIF, y la acción «A cómic» desde la selección múltiple. La etiqueta reservada `comic` se añade y se quita sola.

El estado del proyecto y las decisiones de arquitectura están en [docs/PLAN.md](docs/PLAN.md). La lista de pruebas manuales de cómics está en [docs/PRUEBAS_COMICS.md](docs/PRUEBAS_COMICS.md).

## Desarrollo

```sh
flutter pub get
flutter run
flutter test
```

`flutter test` incluye las reglas automáticas, el etiquetado en lote, la etiqueta automática `multiple` y las pruebas de base de datos de cómics (SQLite en memoria).

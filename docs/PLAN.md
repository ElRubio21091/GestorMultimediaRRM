# Plan del proyecto

> Para retomar en sesión nueva: `docs/RESUMEN_TACTICO.md`.

## Objetivo

App móvil privada estilo "booru" para guardar imágenes, vídeos y GIF en el propio móvil, etiquetarlos y filtrarlos por etiqueta, tipo y fecha. Sin servidor, sin cuenta, sin anuncios. El contenido no debe aparecer en la galería del sistema.

## Decisiones

- Todo local. Almacenamiento privado de la app (`getApplicationDocumentsDirectory()/media/`), sin usar `.nomedia`.
- Las miniaturas viven en `media/thumbs/`, dentro de la carpeta privada (PNG para imágenes/GIF, JPEG para vídeos).
- En la BD se guardan siempre rutas RELATIVAS (`media/<hash>.jpg`), nunca absolutas.
- El nombre del archivo es el SHA-256 del contenido. Ese hash es también la clave primaria de `media`.
- Base de datos: **sqflite** (SQL visible, sin generación de código).
- Estilo de trabajo: código completo + explicación de cada bloque.
- Al desinstalar la app o resetear el móvil se pierde el almacenamiento privado: hacer copias con el paso 8.
- Los nombres de etiqueta se normalizan a minúsculas y sin espacios sobrantes.

## Base de datos (paso 3)

Archivo `gestor_multimedia.db` en `getDatabasesPath()`, versión 2.

- `media(id TEXT PK, relative_path TEXT UNIQUE, type, date INTEGER, hash, size INTEGER, thumbnail_path TEXT)`
- `tags(id INTEGER PK AUTOINCREMENT, name TEXT UNIQUE, kind TEXT DEFAULT 'normal')`
- La v2 añade `tags.kind` con `ALTER TABLE` para no perder las etiquetas ya creadas.
- `media_tags(media_id TEXT, tag_id INTEGER, PK(media_id, tag_id), FK con ON DELETE CASCADE)`
- `PRAGMA foreign_keys = ON` e índice `media(date DESC)`.
- Al reimportar un duplicado se usa `UPDATE`, nunca `REPLACE`, para no borrar las etiquetas ya asociadas.

## Filtros (paso 4)

- **Tipo:** chips rápidos (Todo / Imágenes / Videos / GIFs).
- **Etiquetas incluir:** la imagen debe tener TODAS las marcadas (`EXISTS` por cada una).
- **Etiquetas excluir:** la imagen no debe tener NINGUNA (`NOT EXISTS` por cada una).
- **Fecha:** cualquier fecha / hoy / últimos 7 días / últimos 30 días / este año.
- Autocompletado: al escribir se muestran etiquetas existentes que coinciden; en la ficha del archivo aparece "Crear «texto»" y en los filtros "Filtrar «texto»".
- Tocar una miniatura abre el visor a pantalla completa; el botón de etiqueta de la esquina abre la ficha para añadir o quitar etiquetas.

## Pasos

- [x] 1. Estructura del proyecto y cuadrícula
- [x] 2. Importar archivos desde la galería (copia verificada + opción de borrar originales)
- [x] 3. Base de datos SQLite + registro inicial de los archivos ya importados
- [x] 4. Etiquetas y filtros (autocompletado, incluir/excluir, fecha)
- [x] 5. Visor a pantalla completa (imagen, GIF, vídeo; deslizar, zoom y controles de vídeo)
- [x] 6. Miniaturas propias en `media/thumbs/` (primer fotograma en imágenes/GIF y vídeo, 320 px)
- [x] 7. Bloqueo con PIN (hasheado en KeyStore, bloqueo al pasar a fondo). Sin huella: decisión del usuario.
- [x] 8. Exportar/importar copia de seguridad (ZIP por streaming, cifrado AES-256 opcional)

## Nota sobre Gradle

`android/gradle.properties` tiene `android.builtInKotlin=true`. Flutter 3.50 sigue mostrando un aviso sobre `photo_manager` porque el plugin contiene un bloque legacy `apply plugin: 'kotlin-android'` dentro de un `if`; es un falso positivo del escáner de texto. La rama moderna se usa igualmente.

Se descartó el plugin `video_thumbnail` para las miniaturas de vídeo: su `android/build.gradle` usa `jcenter()` y AGP 4.1.0, que Gradle 9 ya no acepta. En su lugar hay un canal nativo propio (`VideoThumbChannel.kt`) que usa `MediaMetadataRetriever` del sistema, sin dependencias Gradle añadidas. Las miniaturas se guardan en `media/thumbs/` y se reutilizan si ya existen.

## Bloqueo (paso 7)

- El PIN se guarda como SHA-256 con sal aleatoria en `flutter_secure_storage` (KeyStore de Android), nunca en texto plano.
- Longitud del PIN: 4 a 6 dígitos. Si se olvida, no hay recuperación; la copia de seguridad del paso 8 será la única vía.
- **Solo PIN**: se descartó `local_auth`/huella por decisión del usuario. El paquete no está en `pubspec.yaml`.
- `AppGate` bloquea al iniciar si hay PIN y al pasar la app a segundo plano; al bloquear cierra visores y diálogos con `popUntil` para no dejar contenido visible al volver.
- Ajustes accesibles desde el icono de engranaje de la galería: activar, cambiar o quitar PIN y "Bloquear ahora" para probar.

## Copias de seguridad (paso 8)

- ZIP en `getApplicationDocumentsDirectory()/backups/`, con `manifest.json` (formato 4, fecha, archivos, tipos, etiquetas con su tipo, `deletedAt`, reglas y miniaturas; se aceptan copias v1-v3).
- `ZipFileEncoder` con `streamed: true`: cada archivo se escribe de uno en uno desde `InputFileStream`, sin cargar todo en memoria.
- Contraseña opcional: `archive` deriva la clave y cifra las entradas con AES-256; el nombre lleva el sufijo `_cifrada`.
- Importar: se valida el manifest, se comprueba el SHA-256 de cada archivo antes de aceptarlo y se **fusiona** con la BD actual (`upsertMedia` + etiquetas). Nada se borra.
- Las rutas del manifest se validan (`media/<hash>.<ext>` y `media/thumbs/<hash>.<ext>`) para evitar path traversal.
- `share_plus` permite sacar el ZIP del móvil; `file_picker` permite elegir el ZIP a importar.

## Modificaciones posteriores a los 8 pasos

### Portada

- `aura.jpg` (en la raíz del proyecto) es la imagen de portada. Se registra como asset en `pubspec.yaml` y se usa desde `lib/widgets/app_cover.dart`.
- Aparece en: icono del launcher (todos los tamaños, cuadrado y redondo), splash de Android (`launch_background.xml`), cabecera de la galería y círculo de la pantalla de bloqueo.
- Para cambiarla en el futuro: sustituir `aura.jpg` y regenerar los PNG de `android/app/src/main/res/mipmap-*`.

### Etiquetas por franquicia y personaje

- `tags.kind` distingue `normal`, `franchise` y `character`. Ninguna etiqueta es obligatoria: una foto del perro de la abuela puede tener solo etiquetas normales.
- En la ficha de cada imagen se elige el tipo con el que se crean las etiquetas nuevas; tocar una etiqueta existente cambia su tipo (afecta a todas las imágenes que la usan).
- Los chips muestran el tipo y un color: morado = franquicia, verde = personaje, gris = normal.
- En Filtros hay un selector de franquicia y **Elegir personaje al azar**: consulta los personajes que comparten imagen con esa franquicia, elige uno con `Random` y deja la galería filtrada por franquicia + personaje.
- La copia de seguridad usa formato 4 (añade `deletedAt` y las reglas automáticas); sigue aceptando copias v1-v3.
- Papelera en `media.deleted_at` (BD v3): mover/restaurar solo cambia la BD; *eliminar definitivamente* borra archivo, miniatura y fila. Accesible desde Ajustes.
- Selección múltiple en la galería (AppBar o pulsación larga) con acciones: etiquetar en lote, mover a papelera y copiar a la galería del sistema (`photo_manager`, con aviso y permiso bajo demanda).
- Paginación incremental de 80 en 80 por keyset `(date, id)`; se dispara al llegar al final de la cuadrícula y también desde el visor (`onNearEnd`). Los filtros reinician la paginación.
- Los paneles de Filtros y de ficha usan `scrollableSheet()` (compartido en `lib/widgets/sheet_body.dart`): `SafeArea` + `SingleChildScrollView` con padding para el teclado y la barra de navegación de Android. Hay un check arriba para cerrarlos sin llegar al botón inferior.
- Quitar etiquetas: en la ficha, solo el texto del chip cambia el tipo; la X borra la asociación. En el visor, cada chip lleva X y oculta la etiqueta borrada durante esa sesión.

### Gestor de etiquetas y reglas automáticas

- Ajustes → **Etiquetas**: buscador con resultados por bloques, creación de etiquetas sueltas, cambio de tipo, borrado global con confirmación y regla «al añadir X, añadir también Y y Z».
- BD v4: `tag_rules(source_tag, extras_json)`; `TagRule`/`TagCatalogEntry` en `lib/models/tag_rule.dart`.
- «Serie» no es un tipo nuevo: es Franquicia.
- Borrar globalmente quita la etiqueta del catálogo y de todas las imágenes (CASCADE), y limpia las reglas donde era origen o extra.
- La regla se dispara en altas manuales (ficha de imagen y etiquetado en lote) y no se deshace al quitar la etiqueta origen. Desde la ficha de la etiqueta se puede **aplicar la regla a las imágenes existentes** que ya la llevan (solo añade extras que falten; incluye papelera y páginas de cómic).
- `extrasFor()` evita el origen, duplicados y la recursión. Ejemplo: `vaporeon` → `pokemon` (franquicia) + `eeveelution` (normal).
- Etiqueta reservada `multiple`: se añade sola cuando una imagen tiene 2 o más etiquetas de tipo Personaje y se quita al bajar a 1 o 0. No se toca a mano, no aparece en sugerencias ni reglas y se recalcula al abrir la BD y tras cada cambio de etiquetas.
- No hay límite fijo de etiquetas; el buscador y el recorte de sugerencias de `TagInput` evitan que un catálogo grande haga la interfaz pesada.
- Pruebas headless en `test/tag_rule_test.dart` (`flutter test`), útiles sin móvil.
- Arranque: `syncFilesystem()` ya no corre en cada inicio; solo una vez si la BD está vacía, con marcador `.library_synced`. Reparación manual desde Ajustes.
- Paginación fiable: botón «Cargar más», disparo con `NotificationListener<ScrollNotification>`, `debugPrint` del cursor `(date, id)` y del número de filas, mensaje cuando no hay más y `_reloadGeneration` para descartar páginas en vuelo. Causa real del fallo: `loadAll()` devolvía una lista de longitud fija y `addAll()` fallaba; las listas de `loadAll()` y `loadTagCatalog()` ahora son crecibles y las pantallas guardan `List.from(...)`.
- Visor a pantalla completa sin chips de etiquetas (el usuario las revisa desde el menú donde las pone); se quitó el código de borrado de tags del visor, que sigue disponible en la galería.
- GIF nuevos: extensión deducida de `mimeTypeAsync`, título/ruta y cabecera `GIF8`, para que no se clasifiquen como imágenes.
- `untagged` pasa a ser «Pendientes»: ya no se quita al añadir tags; se retira con el botón «Revisado» solo de los seleccionados que tienen tags reales. Chip «Pendientes» y «Sel. todo» en los filtros. Sin backfill.
- Editor de reglas compartido en `lib/widgets/rule_editor.dart`; se abre al crear una etiqueta nueva desde el panel de etiquetado, con opción de dejarla sin regla.
- Marca inicial: todo archivo **nuevo** importado recibe `untagged` (normal); los duplicados conservan sus etiquetas. Al añadir cualquier etiqueta real (o una automática) se quita `untagged`. No se aplica al restaurar copias.
- Etiquetado múltiple: se pueden elegir varias etiquetas con su propio tipo antes de aplicarlas. `expandTagsWithRules()` + `addTagsToMediaBatch()` aplican todas las etiquetas y sus reglas en una sola transacción; la ficha individual usa el mismo camino. La hoja de etiquetado múltiple permite además quitar etiquetas de todos los seleccionados (incluida «Pendiente») sin perder la selección.

## Seguridad del móvil de pruebas

Al empezar: activar Depuración USB, "Instalar vía USB" y "Depuración USB (ajustes de seguridad)"; cable en modo transferencia; aceptar el aviso solo en el PC propio.

Al terminar, en este orden: revocar autorizaciones de depuración, desactivar "Depuración USB (ajustes de seguridad)", desactivar "Instalar vía USB", desactivar Depuración USB y desconectar el cable. La versión con datos reales debe instalarse como release (`flutter build apk --release`).

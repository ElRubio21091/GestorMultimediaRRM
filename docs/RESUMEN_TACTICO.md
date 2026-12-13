# Resumen táctico — GestorMultimediaRRM

> Leer este archivo al empezar una sesión nueva. Está escrito para que otra
> sesión pueda continuar sin repasar toda la conversación.

## Estado actual

- Último commit subido: el más reciente de `git log` — *Visor limpio, Pendientes, GIF y reglas al crear tags*. `origin/main` sincronizado (anterior = `5fca37c`).
- Pasos **1 a 8 completados y probados por el usuario en el móvil**. También probados: portada, etiquetas tipadas, arreglo de paneles, papelera, selección múltiple, exportar a galería, paginación, quitar etiquetas, gestor de etiquetas, reglas automáticas, marca inicial `untagged`, etiquetado múltiple con varias etiquetas, arranque rápido y paginación con biblioteca grande.
- **Cómics, fase 1 probada, aprobada y subida** (`778a8d3`): BD v5, modelo `Comic`, `TagKind.comic`, filtro de páginas ocultas, APIs de cómics y copia de seguridad v5.
- **Cómics, fase 2 probada, aprobada y subida** (`f44037f`): pantalla de cómics con lista, portada, creación, renombrado y borrado; acceso con el icono de libros en la barra superior.
- **Cómics, fase 3 probada, aprobada y subida** (`a3f8ef1`): editor con páginas ordenables, añadir imágenes ya subidas, quitar páginas y etiquetar cada página.
- **Cómics, fase 4 probada, aprobada y subida**: lector a pantalla completa con deslizamiento, zoom y GIF animados.
- **Cómics, fase 5 descartada por el usuario**: no se importará directamente de la galería del móvil al cómic; basta con la biblioteca interna de la app.
- **Cómics, fase 6 probada, aprobada y subida** (`59818b8`): acción «A cómic» en la selección múltiple de la galería, con selector de cómic existente o creación al vuelo. La fase 5 se descartó y la 7 está abajo.
- **RETOMAR si se quiere publicar:** guía completa en [README_PUBLICACION.md](README_PUBLICACION.md). Decisión: APK directo/GitHub Releases, gratis y sin cuentas; aparcado. La intención es publicar una **copia** del proyecto, no el original (el original se queda para uso personal). No se ha tocado nada de release.
- Este resumen se escribió antes del paso 8 y se actualiza con cada modificación.
- Idioma de trabajo: **español**. Estilo: **código completo + explicación de cada bloque**.
- Regla: **no avanzar de paso sin que el usuario lo pida**; cada paso debe dejar la app funcionando.

## Entorno

- Proyecto: `C:\Users\Raul\Desktop\ProyectoPersonal\gestor_multimedia_rrm`
- Windows 11, Flutter **3.50.0 stable**, Dart 3.14.0, Android SDK 36.
- Móvil de pruebas: Xiaomi `24095PCADG` (HyperOS/MIUI).
- Git: rama `main`, remoto `https://github.com/ElRubio21091/GestorMultimediaRRM.git`.
- Historial: `3ca6c31` → `f4175a2` → `c81771f` → `fffb1fe` → `e1989ee` → `70c7f92` (paso 4) → `cf62c9a` (paso 5/6) → `26ac0ec` (paso 7) → `664f0b0` (paso 8) → `eb728c9` → `20e0ec6` → `edac69d` → `b9f4e54` → `3512e0a` → `0ad7616` → `6babe72` → `d08245e` → `390dcc3` → `b040fe3` → `7dc4930` → `ba2f794` → `5fca37c` → (el más reciente de `git log`).

## Dependencias

`sqflite 2.4.6`, `photo_manager 3.12.0`, `material_ui 1.11.0`, `crypto`, `path`,
`path_provider`, `video_player 2.14.1`, `flutter_secure_storage 11.2.0`,
`archive 4.7.1`, `share_plus 13.3.1`, `file_picker 13.4.1`.
Pruebas: `sqflite_common_ffi 2.4.8` (solo `dev_dependencies`, usa SQLite real en memoria).
No hay `local_auth` (se descartó: usuario quiere **solo PIN**).

## Archivos y papel

| Archivo | Papel |
|---|---|
| `lib/main.dart` | Inicializa plugins, `MediaStorage.open()`, tema oscuro, `home: AppGate` |
| `lib/app_gate.dart` | Bloqueo al arrancar y al pasar a fondo; cierra visores con `popUntil` |
| `lib/models/media_item.dart` | `MediaItem`, `DateFilter`, `TagKind` y `TagEntry` (etiquetas con tipo) |
| `lib/models/tag_rule.dart` | `TagRule`, `TagCatalogEntry` y `extrasFor()` (reglas automáticas) |
| `lib/models/comic.dart` | Modelo `Comic` y generador de `uid` estable |
| `lib/services/database.dart` | BD sqflite v5: `media(deleted_at)`, `tags(kind)`, `tag_rules`, `media_tags`, `comics`, `comic_pages`; filtros, paginación, reglas, personajes y CRUD de cómics |
| `lib/widgets/app_cover.dart` | Portada `aura.jpg` reutilizable (cabecera + pantalla de bloqueo) |
| `lib/services/media_storage.dart` | Carpeta privada, importación verificada por hash, `syncFilesystem`, delegados y APIs de cómics |
| `lib/services/thumbnail_service.dart` | Miniaturas 320 px en `media/thumbs/` (PNG imágenes/GIF, JPEG vídeo) |
| `lib/services/auth_service.dart` | PIN SHA-256 con sal en `flutter_secure_storage` |
| `android/.../VideoThumbChannel.kt` | `MethodChannel` con `MediaMetadataRetriever` para miniaturas de vídeo |
| `lib/screens/home_screen.dart` | Cuadrícula con paginación, selección múltiple, chips de tipo, filtros, ficha de etiquetas, acceso a cómics y engranaje |
| `lib/screens/comics_screen.dart` | Lista de cómics: portada, páginas, crear, renombrar y borrar |
| `lib/screens/comic_editor_screen.dart` | Editor del cómic: páginas numeradas, ordenar, añadir, quitar y etiquetar |
| `lib/screens/comic_reader_screen.dart` | Lector del cómic a pantalla completa: deslizar, zoom y GIF |
| `lib/screens/library_picker_screen.dart` | Selector de imágenes ya guardadas (solo imagen/GIF) para el cómic |
| `lib/widgets/media_tag_sheet.dart` | Hoja de etiquetas por página, reutilizable fuera de la galería |
| `lib/widgets/comic_title_dialog.dart` | Diálogo compartido para pedir el título de un cómic |
| `lib/screens/picker_screen.dart` | Selector de galería del sistema (`photo_manager`) |
| `lib/screens/viewer_screen.dart` | Visor: PageView, zoom, play/pausa y progreso de vídeo |
| `lib/screens/lock_screen.dart` | Pantalla de PIN |
| `lib/screens/settings_screen.dart` | Activar/cambiar/quitar PIN, entrada a etiquetas, copias y papelera, "Bloquear ahora" |
| `lib/screens/tag_manager_screen.dart` | Gestor de etiquetas: buscador, tipos, borrado global y reglas |
| `lib/screens/trash_screen.dart` | Papelera: restaurar, borrar definitivamente y vaciar |
| `lib/widgets/sheet_body.dart` | `scrollableSheet()` compartido por la galería y el gestor |
| `lib/widgets/tag_input.dart` | `TagInput` compartido, con sugerencias recortadas |
| `lib/services/backup_service.dart` | Exportar ZIP streaming (formato 5) y restaurar verificando SHA-256, con cómics |
| `lib/screens/backup_screen.dart` | UI de exportar/importar, contraseña y compartir |
| `test/tag_rule_test.dart` | Pruebas headless de reglas (sin móvil) |
| `test/comic_database_test.dart` | Pruebas de BD real en memoria: duplicados, orden, etiqueta reservada, borrado y restauración |
| `test/bulk_tag_test.dart` | Pruebas de recuento y borrado de etiquetas en lote |
| `test/multiple_tag_test.dart` | Pruebas de la etiqueta automática `multiple` y de aplicar reglas a imágenes existentes |
| `docs/PRUEBAS_COMICS.md` | Lista de comprobación manual de cómics para el móvil |
| `docs/PLAN.md` | Plan de 8 pasos con decisiones |
| `docs/RESUMEN_TACTICO.md` | Este archivo: punto de control para sesión nueva |
| `docs/README_PUBLICACION.md` | **RETOMAR**: costes, opciones y checklist para publicar (APK directo); sin ejecutar |

## Decisiones clave

- **100 % local**: `getApplicationDocumentsDirectory()/media/`, invisible para la galería, sin `.nomedia`.
- Rutas en BD **siempre relativas** (`media/<hash>.jpg`), nunca absolutas.
- Nombre de archivo = **SHA-256 del contenido**; ese hash es la PK de `media`.
- Duplicados: `UPDATE`, **nunca `REPLACE`**, para conservar etiquetas.
- Etiquetas normalizadas a minúsculas; incluir = TODAS, excluir = NINGUNA.
- `tags.kind` = `normal`/`franchise`/`character`/`comic`; **ningún tipo es obligatorio**. «Serie» = Franquicia. `comic` es una etiqueta reservada y automática.
- **Cómic** = colección ordenada de imágenes existentes (`comics` + `comic_pages`); no duplica archivos. Una imagen no se repite en el mismo cómic, pero sí puede estar en varios. Sus páginas se ocultan de la galería y de «Pendientes»; al quitar la página o borrar el cómic vuelven a la galería. Borrar un cómic nunca borra las imágenes.
- Las reglas automáticas se aplican **solo en altas manuales** (ficha y lote); no en importaciones ni en imágenes antiguas, y no se deshacen al quitar la etiqueta origen.
- Borrar una etiqueta desde el gestor es global: la quita del catálogo, de todas las imágenes y de las reglas donde apareciera.
- Los archivos **nuevos** importados reciben `untagged` (normal); los duplicados conservan sus etiquetas. Al añadir una etiqueta real desaparece `untagged`.
- En el etiquetado múltiple se pueden acumular varias etiquetas, cada una con su propio tipo, y aplicarlas todas con un solo botón.
- `aura.jpg` es la portada: asset + icono launcher (cuadrado/redondo) + splash + cabeceras.
- Miniaturas en `media/thumbs/`, reutilizadas si existen.
- `video_thumbnail` se descartó: usa `jcenter()`/AGP 4.1.0 y Gradle 9 lo rechaza.
- `android.builtInKotlin=true`. El aviso KGP de `photo_manager` es un **falso positivo** del escáner de texto; compila igual.
- Bloqueo **solo con PIN**, sin huella.

## Modificaciones posteriores al paso 8

- **Portada**: `aura.jpg` en la raíz, registrada en `pubspec.yaml`. Iconos `mipmap-*/ic_launcher.png` e `ic_launcher_round.png`, splash `launch_background.xml`, `AppCover.banner` en la galería y `AppCover.circle` en el PIN.
- **Etiquetas tipadas**: en la ficha se elige el tipo de las nuevas (`ChoiceChip`); tocar una etiqueta existente abre un `SimpleDialog` para cambiar su tipo. Colores: morado franquicia, verde personaje, gris normal.
- **Personaje aleatorio**: Filtros → selector de franquicia → *Elegir personaje al azar* (`Random` sobre `charactersForFranchise`) → aplica `includeTags = {franquicia, personaje}` y cierra el sheet.
- La BD pasa a **v2** (`ALTER TABLE tags ADD COLUMN kind ...`); las etiquetas antiguas quedan como `normal` y luego a **v3** (`ALTER TABLE media ADD COLUMN deleted_at`) para la papelera.
- Arreglo de UI: `scrollableSheet()` (extraído a `lib/widgets/sheet_body.dart`) envuelve los paneles en `SafeArea(top: false)` + `SingleChildScrollView`, con padding de teclado (`viewInsets`) y de barra de navegación. Así no sale *bottom overflowed by 88 px* al crear tags y los 3 botones de Android no tapan *Listo*. Además hay un **check** arriba en Filtros y en la ficha para cerrar sin depender del botón inferior.
- El backup pasó a **formato 2** (`{name, kind}`), luego a **formato 3** (`deletedAt`) y ahora a **formato 4** (reglas); acepta copias v1-v3.

## Papelera, selección múltiple y paginación (probado y subido)

- **Papelera**: `media.deleted_at`; `loadAll()` solo activos, `loadTrashed()` para la papelera. Mover/restaurar solo cambia la BD (archivos intactos). *Eliminar definitivamente* Borra fila, archivo y miniatura. Ajustes → Papelera.
- **Selección múltiple**: botón en la AppBar o pulsación larga; barra inferior con *Etiquetar*, *Papelera* y *A galería*. Etiquetar aplica tipo + tag a todos los seleccionados.
- **Exportar**: `PhotoManager.editor.saveImageWithPath` / `saveVideo` con permiso bajo demanda; es copia, la app conserva su archivo privado. Aviso previo porque el contenido deja de ser privado.
- **Paginación**: `limit: 80` con keyset `(date, id)` en vez de `OFFSET`; `ScrollController` carga más al acercarse al final y el visor pide la página siguiente con `onNearEnd`. Los filtros reinician la paginación.
- Arreglo posterior: en la ficha, el `GestureDetector` envolvía todo el `Chip` y la X abría el diálogo de tipo en vez de borrar. Ahora solo el texto (icono + nombre) cambia el tipo y la X borra. El visor también permite quitar etiquetas con su X (ocultándolas en la sesión y borrándolas de la BD).
- Verificado: `dart format lib`, `flutter analyze` (sin avisos) y `flutter build apk --debug` (solo el aviso KGP conocido). Todo probado por el usuario en móvil.

## Gestor de etiquetas y reglas automáticas (probado y subido)

- Ajustes → **Etiquetas**: buscador con `LIKE` y resultados de 100 en 100, botón **+** para crear una etiqueta suelta, ficha con tipo, regla y borrado global.
- BD **v4**: tabla `tag_rules(source_tag, extras_json)`; los extras son `TagEntry` JSON. `setTagKind` mantiene coherentes las copias dentro de las reglas; `deleteTagGlobally` limpia origen y extras en reglas y borra asociaciones por CASCADE.
- **Borrar globalmente** confirmado con nº de imágenes y nº de reglas afectadas.
- **Regla**: al añadir manualmente la etiqueta origen (ficha individual o etiquetado múltiple), `addTagToMediaWithRules()` añade los extras respetando su tipo; `extrasFor()` excluye el origen, deduplica y aplica un solo nivel (sin recursión). Ejemplo: `vaporeon` (personaje) → `pokemon` (franquicia) + `eeveelution` (normal).
- La regla **no** se aplica al importar ZIP ni a imágenes antiguas; quitar la etiqueta origen **no** quita los extras.
- Copias **formato 4**: `manifest.json` incluye `rules`; se siguen aceptando v1-v3.
- Widgets compartidos: `scrollableSheet()` y `TagInput` (con sugerencias recortadas a 30).
- Verificación sin móvil: `dart format lib test` ✅, `flutter analyze` ✅, **`flutter test` → 5 pruebas ✅**, `flutter build apk --debug` ✅.

## Marca inicial `untagged` (probada y subida)

- Constante `untaggedTag` en `lib/models/media_item.dart`.
- `MediaStorage.importAsset()` añade `untagged` solo cuando `alreadyThere == false`; los duplicados no se tocan.
- `addTagToMediaWithRules()` quita `untagged` en cuanto se añade una etiqueta distinta (incluidas las etiquetas automáticas de una regla).
- No se aplica al restaurar copias: cada archivo importado conserva las etiquetas que tenía en el ZIP.

## Etiquetado múltiple con varias etiquetas (probado y subido)

- El panel de selección múltiple ya no aplica al elegir: acumula chips `tipo: etiqueta`, cada uno con su tipo, se pueden quitar con la X y se aplican todos con **Añadir N etiquetas a M archivos** (o el check superior). Al aplicar se cierra el panel y se sale de la selección.
- `expandTagsWithRules()` (en `lib/models/tag_rule.dart`) genera la secuencia: cada etiqueta escrita con su tipo más los extras de su regla, sin recursión. `addTagsToMediaBatch()` (BD) lo guarda todo en **una sola transacción** y quita `untagged` si se añadió alguna etiqueta real.
- La ficha individual usa el mismo camino (`addTagToMediaWithRules` delega en el lote), así reglas y limpieza de `untagged` son idénticas en ambos sitios.
- Verificación sin móvil: `dart format lib test` ✅, `flutter analyze` ✅, **`flutter test` → 8 pruebas ✅**, `flutter build apk --debug` ✅ (solo el aviso KGP conocido).

## Arranque lento y paginación (probado y subido)

- Causa del arranque lento: `MediaStorage.open()` llamaba siempre a `syncFilesystem()`, que calcula el SHA-256 de **todos** los archivos (vídeos incluidos), revisa miniaturas y hace `upsert` antes de `runApp`.
- **Bloque A hecho**: `syncFilesystem()` solo se ejecuta una vez si la BD está vacía (migración antigua); se marca con el archivo `<documentos>/.library_synced`. Si la BD ya tiene datos, se marca sin escanear. Queda una acción manual en Ajustes → **Reparar biblioteca** (con confirmación) para registrar archivos metidos a mano.
- **Bloque B hecho**: la celda pasiva del spinner se cambia por un botón **«Cargar más»** (mientras carga sí muestra spinner), y la carga automática usa `NotificationListener<ScrollNotification>` con umbral 600. `_loadMore()` imprime por `debugPrint` el cursor `(date, id)` y cuántas filas devuelve; si vienen 0 muestra «No hay más archivos» y desactiva `_hasMore`. Se añade `_reloadGeneration` para descartar páginas en vuelo si cambian los filtros o se importa algo. El visor sigue usando el mismo `_loadMore` vía `onNearEnd`.
- **Causa real encontrada gracias al error del móvil**: `Unsupported operation: cannot add to a fixed-length list`. `MediaDatabase.loadAll()` devolvía `.toList(growable: false)`; `_reload()` asignaba esa lista fija a `_allItems` y `_loadMore()` hacía `addAll()`. Lo mismo pasaba en `loadTagCatalog()`, dentro del gestor de etiquetas.
- Arreglo: `loadAll()` y `loadTagCatalog()` devuelven listas crecibles, y `home_screen`/`tag_manager_screen` guardan `List.from(...)` como defensa. La instrumentación del `debugPrint` se conserva para futuras incidencias.
- Verificación: `dart format lib test` ✅, `flutter analyze` ✅, `flutter test` → 8 pruebas ✅, `flutter build apk --debug` ✅ (solo el aviso KGP conocido). **Probado por el usuario en el móvil con la biblioteca grande: abre mucho más rápido y la paginación carga más archivos correctamente.**

## Visor sin etiquetas (probado y subido)

- El usuario pidió que al abrir una imagen a pantalla completa **no aparezcan los chips de etiquetas**: con elementos que tienen muchos tags tapaban la imagen. Las etiquetas se revisan y se quitan desde el menú de la galería, donde se ponen.
- `lib/screens/viewer_screen.dart`: se elimina el bloque `Wrap` de `Chip` de la barra inferior, junto con el estado `_removedTagKeys`, `_tagKey()` y `_kindColor()` que solo servían a esos chips.
- Se conservan la barra superior (nombre, contador, cerrar) y la inferior (controles de vídeo / texto de ayuda). `removeTagFromMedia()` sigue disponible en `home_screen.dart`.

## GIF nuevos, «Pendientes» y reglas al crear tags (probado y subido)

- **GIF**: `_extensionFor()` en `media_storage.dart` usa primero `asset.mimeTypeAsync` (mapeado a extensión, `image/gif` → `.gif`), después el título/ruta y, si no hay nada, la cabecera `GIF8` del archivo. Antes caía en `.jpg` y el GIF salía en «Imágenes». No se corrigen los GIF ya importados, solo los nuevos.
- **`untagged` ya no se borra solo**: `addTagsToMediaBatch()` en `database.dart` sigue aplicando reglas pero no elimina la marca. La ficha individual también se beneficia porque delega en ese método.
- **«Pendientes»**: chip en la barra de filtros que usa `includeTags: {'untagged'}`; el tag interno sigue llamándose `untagged` por compatibilidad con copias, solo cambia el texto visible. Botón «Sel. todo» marca los 80 archivos ya cargados; botón «Revisado» en la barra de selección llama a `clearUntagged(ids)`, que quita la marca solo a los seleccionados que tienen algún tag real (protección `EXISTS` en SQL).
- **Sin backfill**: no se marca a los archivos antiguos que ya tienen tags; el usuario los da por terminados. Solo aparecen en «Pendientes» los que actualmente llevan `untagged`.
- **Regla al crear tag**: editor extraído a `lib/widgets/rule_editor.dart` y reutilizado en `tag_manager_screen.dart`. En los paneles de etiquetado (lote y ficha), al crear una etiqueta nueva se abre automáticamente su editor de regla; se puede dejar sin regla. `ruleFor()` se añadió como delegado en `media_storage.dart`. Las reglas siguen aplicándose solo en altas manuales.
- Verificación: `dart format lib test` ✅, `flutter analyze` → *No issues found* ✅, `flutter test` → 8 pruebas ✅, `flutter build apk --debug` ✅ (solo el aviso KGP conocido). **Probado por el usuario en el móvil: todo funciona correctamente.**

## Paso 8: copia de seguridad (probado por el usuario)

- ZIP en `getApplicationDocumentsDirectory()/backups/` con `manifest.json` (formato 4, fecha, media, tipos, etiquetas con tipo, `deletedAt`, reglas y miniaturas; se exportan activos y papelera).
- `ZipFileEncoder` con `streamed: true`: `InputFileStream` por archivo; no se carga todo en memoria.
- Contraseña opcional: `archive` usa AES-256 (WinZip AES, clave derivada por PBKDF2). El nombre del ZIP lleva `_cifrada`.
- Importar valida el manifest, comprueba SHA-256 de cada archivo y **fusiona** con la BD (`restoreMedia` → `upsertMedia` + etiquetas); no borra nada.
- Rutas del manifest validadas contra `media/<hash>.<ext>` y `media/thumbs/<hash>.<ext>` (evita path traversal).
- `file_picker 13.x`: API nueva `FilePicker.pickFile()` (ya no `FilePicker.platform`).
- `share_plus 13.x`: API nueva `SharePlus.instance.share(ShareParams(...))`.
- Ya probado por el usuario: exportar, compartir e importar. Con las etiquetas tipadas, conviene repetir una exportación/importación para comprobar que se conserva el tipo.

## Cómics, fase 1 (probada, aprobada y subida)

- **BD v5**: tablas `comics(id, uid, title, created_at, updated_at)` y `comic_pages(comic_id, media_id, position)` con PK `(comic_id, media_id)`, cascadas y orden por `position`. Migración automática desde v4.
- **Modelo** `lib/models/comic.dart`: `Comic` con `uid` estable y `newComicUid()`; la portada es la primera página visible.
- **Etiqueta reservada** `comic` (`TagKind.comic`, visible «Cómic»): se añade al entrar en un cómic y se quita al salir del último, siempre desde la BD. No se puede crear, borrar, cambiar de tipo ni añadir a mano; tampoco se usa en reglas ni aparece en los selectores de tipo.
- **Ocultación**: `loadAll()` excluye las páginas de cómics salvo `includeComicPages: true`. La galería y «Pendientes» las ocultan; papelera, selector de cómics y exportación las incluyen. `charactersForFranchise()` también las ignora.
- **APIs en `MediaStorage`**: listar/crear/renombrar/borrar cómics, cargar/añadir/quitar/reordenar páginas, cómics de una imagen y restaurar un cómic por `uid`.
- **`ImportResult`** devuelve también el `hash`, para poder añadir a un cómic lo recién importado.
- **Copia formato 5**: el manifest incluye `comics` (uid, título, fechas y páginas por hash) y exporta también las páginas ocultas; acepta v1-v5 y no duplica cómics con el mismo `uid`. El resumen muestra cuántos cómics entraron.
- Verificación sin móvil: `dart format lib test` ✅, `flutter analyze` → *No issues found* ✅, `flutter test` → 8 pruebas ✅, `flutter build apk --debug` ✅ (solo el aviso KGP conocido).
- Pendiente: nada de cómics. La fase 5 (importar del móvil) se descartó por decisión del usuario; la fase 7 está más abajo.

## Cómics, fase 2 (probada, aprobada y subida)

- Nuevo `lib/screens/comics_screen.dart`: lista de cómics con portada (primera página visible), título y número de páginas; estado vacío con botón para crear.
- Crear pide el título en un diálogo; renombrar reutiliza el mismo diálogo con el título actual; borrar pide confirmación y avisa de que las imágenes vuelven a la galería.
- Acceso desde la galería con el icono `Icons.auto_stories_outlined` en la barra superior, a la izquierda de «Seleccionar varias». Al volver se recarga la galería.
- Tocar un cómic abre el editor (fase 3).
- **Arreglo tras prueba**: crear/renombrar lanzaba el assert `_dependents.isEmpty`. El `TextEditingController` se destruía al completarse `showDialog`, mientras el `TextField` aún existía durante la animación de salida. Ahora el diálogo es un `StatefulWidget` propio (`_TitleDialog`) y destruye el controlador en su `dispose()`.
- Verificación sin móvil: `dart format lib test` ✅, `flutter analyze` → *No issues found* ✅, `flutter test` → 8 pruebas ✅, `flutter build apk --debug` ✅ (solo el aviso KGP conocido).
- Aprobada por el usuario y subida en `f44037f`.

## Cómics, fase 3 (probada, aprobada y subida)

- Nuevo `lib/screens/comic_editor_screen.dart`: lista vertical de páginas numeradas con miniatura, nombre de archivo, avisos «Pendiente» y «En papelera» y etiquetas visibles.
- Ordenar: asa de arrastre con `ReorderableDragStartListener`; al soltar se guarda el orden con `reorderComicPages` (usa `onReorderItem`, no el `onReorder` obsoleto).
- Quitar página: botón de quitar con confirmación; la imagen vuelve a la galería (o sigue en la papelera si ya estaba allí). La etiqueta `comic` se retira sola si no está en otro cómic.
- Añadir: botón de la barra y botón flotante abren `lib/screens/library_picker_screen.dart`.
- Nuevo `lib/screens/library_picker_screen.dart`: selector de imágenes ya guardadas. Solo imágenes y GIF, incluye páginas de otros cómics con la marca «En otro cómic» y excluye las del cómic actual. Devuelve los ids elegidos.
- Etiquetar: botón de etiqueta por página abre `lib/widgets/media_tag_sheet.dart`, una hoja con el mismo comportamiento que la ficha de la galería (tipos, sugerencias, quitar etiquetas, «Marcar como revisada»). Protege `comic` y `untagged` como etiquetas internas. Al crear una etiqueta nueva desde esta hoja también se abre el editor de su regla automática, igual que en la galería.
- `loadAll()` acepta ahora `types` además de `type`, para pedir imagen + GIF en una sola consulta. `loadMediaTags(mediaId)` refresca las etiquetas de una página tras aplicar reglas automáticas.
- Verificación sin móvil: `dart format lib test` ✅, `flutter analyze` → *No issues found* ✅, `flutter test` → 8 pruebas ✅, `flutter build apk --debug` ✅ (solo el aviso KGP conocido).
- Aprobada por el usuario y subida en `a3f8ef1`.

## Cómics, fase 4 (probada, aprobada y subida)

- Nuevo `lib/screens/comic_reader_screen.dart`: lector a pantalla completa con `PageView` horizontal, una página por pantalla.
- Carga solo páginas visibles (`loadComicPages(includeTrashed: false)`): lo que está en papelera no se muestra.
- Cada página usa `InteractiveViewer` (`minScale: 0.8`, `maxScale: 6`) e `Image.file`, así que los GIF se animan solos.
- Tocar la imagen muestra u oculta la barra superior (cerrar, título y «página/total») y la ayuda inferior.
- Precarga la página anterior y la siguiente al cambiar para reducir parpadeos con imágenes grandes.
- Estado vacío si el cómic no tiene páginas visibles, con botón «Volver».
- Entradas al lector:
  - En la lista de cómics, botón de reproducción en cada cómic con páginas.
  - En el editor, botón de reproducción en la barra superior cuando hay alguna página visible.
- Verificación sin móvil: `dart format lib test` ✅, `flutter analyze` → *No issues found* ✅, `flutter test` → 8 pruebas ✅, `flutter build apk --debug` ✅ (solo el aviso KGP conocido).
- Aprobada por el usuario y subida.

## Cómics, fase 6 (probada, aprobada y subida)

- En la barra de acciones de la selección múltiple de la galería hay una acción nueva **«A cómic»**, la primera de las cinco.
- Solo se añaden imágenes y GIF; si hay vídeos seleccionados se ignoran y se avisa en el mensaje final.
- Al pulsarla se abre una hoja con:
  - «Crear un cómic nuevo», que pide el título y crea el cómic antes de añadir.
  - La lista de cómics existentes con título y número de páginas.
- Las imágenes se añaden en el orden en que aparecen en la galería y al final del cómic.
- El selector de título se extrajo a `lib/widgets/comic_title_dialog.dart` (`askComicTitle`) para compartirlo entre la lista de cómics y la galería. `ComicsScreen` usa ahora ese mismo diálogo.
- Al terminar: se sale de la selección, se recarga la galería (las imágenes dejan de verse sueltas) y se muestra cuántas se añadieron o si algo se ignoró.
- No se repiten páginas dentro del mismo cómic: `addPagesToComic` ya lo evita.
- Verificación sin móvil: `dart format lib test` ✅, `flutter analyze` → *No issues found* ✅, `flutter test` → 8 pruebas ✅, `flutter build apk --debug` ✅ (solo el aviso KGP conocido).
- Aprobada por el usuario y subida en `59818b8`.

## Cómics, fase 7 (implementada, pendiente de la prueba final en el móvil)

- **Pruebas automáticas de BD**: nuevo `test/comic_database_test.dart` con SQLite real en memoria (`sqflite_common_ffi`). Cubre:
  - añadir páginas no repite y respeta el orden;
  - la etiqueta `comic` solo se quita al salir del último cómic;
  - quitar una página la devuelve a la galería;
  - borrar el cómic devuelve sus imágenes sin borrarlas y sin dejar la etiqueta;
  - la galería oculta las páginas salvo con `includeComicPages`;
  - restaurar el mismo `uid` no duplica el cómic.
- Para poder abrir una BD concreta en las pruebas, `MediaDatabase.open()` acepta un `path` opcional; la app sigue usando la ruta por defecto.
- Total actual: **14 pruebas** (8 de reglas + 6 de cómics).
- Nuevo `docs/PRUEBAS_COMICS.md`: lista de comprobación manual para el móvil, incluidas galería, Pendientes, papelera, lector, «A cómic», copia de seguridad y regresiones.
- **Etiquetado múltiple mejorado** (`lib/screens/home_screen.dart`): al añadir etiquetas a varios archivos la hoja ya no se cierra. Muestra debajo «Quitar de los seleccionados» con las etiquetas que ya tienen (y su recuento, por ejemplo `pokemon 3/5`) y una × para quitarlas de todos de una vez, incluida «Pendiente». Así se puede añadir una etiqueta y marcar como revisado sin perder la selección.
  - `untagged` se quita con `clearUntagged`, que exige al menos una etiqueta real.
  - El resto se quita con `removeTagFromMediaBatch`; la etiqueta reservada `comic` queda protegida.
  - Al cerrar la hoja, si hubo cambios, se sale de la selección y se recarga la galería.
- Nuevas pruebas `test/bulk_tag_test.dart`: recuento de etiquetas por selección, borrado en lote y protección de `comic`.
- **Aplicar reglas a imágenes existentes** (`tag_manager_screen.dart` + `applyRuleToExisting()`): al abrir una etiqueta con regla aparece «Aplicar regla a N imágenes». Pide confirmación, añade solo los extras que falten (nunca quita) y actúa también sobre papelera y páginas de cómic. Es idempotente.
- **Etiqueta reservada `multiple`** (`media_item.dart`): se añade sola cuando una imagen tiene 2 o más etiquetas de tipo Personaje y se quita al bajar a 1 o 0. No se puede añadir, quitar ni reclasificar a mano (como `comic`), no aparece en sugerencias ni en reglas y la ficha del gestor solo la muestra. Se recalcula en cada alta/baja de etiquetas, cambios de tipo, borrados globales y al aplicar reglas; además se repara al abrir la base con dos consultas indexadas (sin recorrer imagen por imagen), por lo que el arranque no se resiente.
- Nuevas pruebas `test/multiple_tag_test.dart`: alta/baja automática, protección, cambio de tipo, aplicación de reglas y reparación al reabrir la BD.
- Total actual: **22 pruebas** (8 de reglas + 6 de cómics + 2 de etiquetado múltiple + 6 de `multiple`).
- Verificación sin móvil: `dart format lib test` ✅, `flutter analyze` → *No issues found* ✅, `flutter test` → 22 pruebas ✅, `flutter build apk --debug` ✅ (solo el aviso KGP conocido).
- No hacer commit hasta que el usuario recorra la lista y apruebe el cierre.

## Comandos útiles

```powershell
cd "C:\Users\Raul\Desktop\ProyectoPersonal\gestor_multimedia_rrm"
flutter devices
flutter run          # r = hot reload, R = hot restart, q = salir
flutter analyze
flutter test           # reglas automáticas, sin necesidad de móvil
flutter build apk --debug
flutter build apk --release   # para la versión con datos reales
git status -sb
```

**No desinstalar la app para probar**: se borraría la carpeta privada con los archivos.

## Rutina de seguridad del móvil de pruebas

Al empezar: activar Depuración USB, "Instalar vía USB" y "Depuración USB (ajustes de seguridad)"; cable en modo transferencia; aceptar el aviso solo en el PC propio.

Al terminar, en este orden: revocar autorizaciones de depuración, desactivar "Depuración USB (ajustes de seguridad)", desactivar "Instalar vía USB", desactivar Depuración USB y desconectar el cable.

## Contexto

El usuario pidió avisar antes de acercarse a **170k tokens** de contexto y hacer esta
actualización para seguir de forma óptima. Este archivo es ese punto de control.
Si se abre sesión nueva: leer `docs/PLAN.md` y este archivo, y continuar por el paso 8.

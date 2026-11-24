# Resumen táctico — GestorMultimediaRRM

> Leer este archivo al empezar una sesión nueva. Está escrito para que otra
> sesión pueda continuar sin repasar toda la conversación.

## Estado actual

- Último commit subido: `664f0b0` — *Paso 8: copia de seguridad ZIP con cifrado opcional*. `origin/main` sincronizado (paso 7 = `26ac0ec`).
- Pasos **1 a 8 completados y probados por el usuario en el móvil**.
- Trabajo actual **sin commitear**: portada `aura.jpg` + etiquetas por franquicia/personaje con personaje aleatorio.
- Este resumen se escribió antes del paso 8 y se actualiza con cada modificación.
- Idioma de trabajo: **español**. Estilo: **código completo + explicación de cada bloque**.
- Regla: **no avanzar de paso sin que el usuario lo pida**; cada paso debe dejar la app funcionando.

## Entorno

- Proyecto: `C:\Users\Raul\Desktop\ProyectoPersonal\gestor_multimedia_rrm`
- Windows 11, Flutter **3.50.0 stable**, Dart 3.14.0, Android SDK 36.
- Móvil de pruebas: Xiaomi `24095PCADG` (HyperOS/MIUI).
- Git: rama `main`, remoto `https://github.com/ElRubio21091/GestorMultimediaRRM.git`.
- Historial: `3ca6c31` → `f4175a2` → `c81771f` → `fffb1fe` → `e1989ee` → `70c7f92` (paso 4) → `cf62c9a` (paso 5/6) → `26ac0ec` (paso 7) → `664f0b0` (paso 8).

## Dependencias

`sqflite 2.4.6`, `photo_manager 3.12.0`, `material_ui 1.11.0`, `crypto`, `path`,
`path_provider`, `video_player 2.14.1`, `flutter_secure_storage 11.2.0`,
`archive 4.7.1`, `share_plus 13.3.1`, `file_picker 13.4.1`.
No hay `local_auth` (se descartó: usuario quiere **solo PIN**).

## Archivos y papel

| Archivo | Papel |
|---|---|
| `lib/main.dart` | Inicializa plugins, `MediaStorage.open()`, tema oscuro, `home: AppGate` |
| `lib/app_gate.dart` | Bloqueo al arrancar y al pasar a fondo; cierra visores con `popUntil` |
| `lib/models/media_item.dart` | `MediaItem`, `DateFilter`, `TagKind` y `TagEntry` (etiquetas con tipo) |
| `lib/services/database.dart` | BD sqflite v2: `media`, `tags(kind)`, `media_tags`; filtros y personajes por franquicia |
| `lib/widgets/app_cover.dart` | Portada `aura.jpg` reutilizable (cabecera + pantalla de bloqueo) |
| `lib/services/media_storage.dart` | Carpeta privada, importación verificada por hash, `syncFilesystem`, delegados |
| `lib/services/thumbnail_service.dart` | Miniaturas 320 px en `media/thumbs/` (PNG imágenes/GIF, JPEG vídeo) |
| `lib/services/auth_service.dart` | PIN SHA-256 con sal en `flutter_secure_storage` |
| `android/.../VideoThumbChannel.kt` | `MethodChannel` con `MediaMetadataRetriever` para miniaturas de vídeo |
| `lib/screens/home_screen.dart` | Cuadrícula, chips de tipo, filtros, ficha de etiquetas, botón engranaje |
| `lib/screens/picker_screen.dart` | Selector de galería (`photo_manager`) |
| `lib/screens/viewer_screen.dart` | Visor: PageView, zoom, play/pausa y progreso de vídeo |
| `lib/screens/lock_screen.dart` | Pantalla de PIN |
| `lib/screens/settings_screen.dart` | Activar/cambiar/quitar PIN, entrada a copias, "Bloquear ahora" |
| `lib/services/backup_service.dart` | Exportar ZIP streaming y restaurar verificando SHA-256 |
| `lib/screens/backup_screen.dart` | UI de exportar/importar, contraseña y compartir |
| `docs/PLAN.md` | Plan de 8 pasos con decisiones |
| `docs/RESUMEN_TACTICO.md` | Este archivo: punto de control para sesión nueva |

## Decisiones clave

- **100 % local**: `getApplicationDocumentsDirectory()/media/`, invisible para la galería, sin `.nomedia`.
- Rutas en BD **siempre relativas** (`media/<hash>.jpg`), nunca absolutas.
- Nombre de archivo = **SHA-256 del contenido**; ese hash es la PK de `media`.
- Duplicados: `UPDATE`, **nunca `REPLACE`**, para conservar etiquetas.
- Etiquetas normalizadas a minúsculas; incluir = TODAS, excluir = NINGUNA.
- `tags.kind` = `normal`/`franchise`/`character`; **ningún tipo es obligatorio**.
- `aura.jpg` es la portada: asset + icono launcher (cuadrado/redondo) + splash + cabeceras.
- Miniaturas en `media/thumbs/`, reutilizadas si existen.
- `video_thumbnail` se descartó: usa `jcenter()`/AGP 4.1.0 y Gradle 9 lo rechaza.
- `android.builtInKotlin=true`. El aviso KGP de `photo_manager` es un **falso positivo** del escáner de texto; compila igual.
- Bloqueo **solo con PIN**, sin huella.

## Modificaciones posteriores al paso 8

- **Portada**: `aura.jpg` en la raíz, registrada en `pubspec.yaml`. Iconos `mipmap-*/ic_launcher.png` e `ic_launcher_round.png`, splash `launch_background.xml`, `AppCover.banner` en la galería y `AppCover.circle` en el PIN.
- **Etiquetas tipadas**: en la ficha se elige el tipo de las nuevas (`ChoiceChip`); tocar una etiqueta existente abre un `SimpleDialog` para cambiar su tipo. Colores: morado franquicia, verde personaje, gris normal.
- **Personaje aleatorio**: Filtros → selector de franquicia → *Elegir personaje al azar* (`Random` sobre `charactersForFranchise`) → aplica `includeTags = {franquicia, personaje}` y cierra el sheet.
- La BD pasa a **v2** (`ALTER TABLE tags ADD COLUMN kind ...`); las etiquetas antiguas quedan como `normal`.
- Arreglo de UI: `_scrollableSheet()` envuelve los dos paneles en `SafeArea(top: false)` + `SingleChildScrollView`, con padding de teclado (`viewInsets`) y de barra de navegación. Así no sale *bottom overflowed by 88 px* al crear tags y los 3 botones de Android no tapan *Listo*. Además hay un **check** arriba en Filtros y en la ficha para cerrar sin depender del botón inferior.
- El backup pasa a **formato 2** (`{name, kind}`), aceptando también copias v1.

## Paso 8: copia de seguridad (probado por el usuario)

- ZIP en `getApplicationDocumentsDirectory()/backups/` con `manifest.json` (formato 2, fecha, media, tipos, etiquetas con tipo y miniaturas).
- `ZipFileEncoder` con `streamed: true`: `InputFileStream` por archivo; no se carga todo en memoria.
- Contraseña opcional: `archive` usa AES-256 (WinZip AES, clave derivada por PBKDF2). El nombre del ZIP lleva `_cifrada`.
- Importar valida el manifest, comprueba SHA-256 de cada archivo y **fusiona** con la BD (`restoreMedia` → `upsertMedia` + etiquetas); no borra nada.
- Rutas del manifest validadas contra `media/<hash>.<ext>` y `media/thumbs/<hash>.<ext>` (evita path traversal).
- `file_picker 13.x`: API nueva `FilePicker.pickFile()` (ya no `FilePicker.platform`).
- `share_plus 13.x`: API nueva `SharePlus.instance.share(ShareParams(...))`.
- Ya probado por el usuario: exportar, compartir e importar. Con las etiquetas tipadas, conviene repetir una exportación/importación para comprobar que se conserva el tipo.

## Comandos útiles

```powershell
cd "C:\Users\Raul\Desktop\ProyectoPersonal\gestor_multimedia_rrm"
flutter devices
flutter run          # r = hot reload, R = hot restart, q = salir
flutter analyze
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

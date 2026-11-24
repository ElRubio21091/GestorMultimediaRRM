# Resumen táctico — GestorMultimediaRRM

> Leer este archivo al empezar una sesión nueva. Está escrito para que otra
> sesión pueda continuar sin repasar toda la conversación.

## Estado actual

- Último commit subido: `26ac0ec` — *Paso 7: bloqueo con PIN (sin huella)*. `origin/main` sincronizado.
- Pasos **1 a 7 completados, compilados y probados por el usuario en el móvil**.
- Paso **8 implementado y compilado** (copia de seguridad), **aún sin commitear** en el árbol de trabajo.
- Este resumen se escribió antes de arrancar el paso 8 y se actualizó al terminarlo.
- Idioma de trabajo: **español**. Estilo: **código completo + explicación de cada bloque**.
- Regla: **no avanzar de paso sin que el usuario lo pida**; cada paso debe dejar la app funcionando.

## Entorno

- Proyecto: `C:\Users\Raul\Desktop\ProyectoPersonal\gestor_multimedia_rrm`
- Windows 11, Flutter **3.50.0 stable**, Dart 3.14.0, Android SDK 36.
- Móvil de pruebas: Xiaomi `24095PCADG` (HyperOS/MIUI).
- Git: rama `main`, remoto `https://github.com/ElRubio21091/GestorMultimediaRRM.git`.
- Historial: `3ca6c31` → `f4175a2` → `c81771f` → `fffb1fe` → `e1989ee` → `70c7f92` (paso 4) → `cf62c9a` (paso 5/6) → `26ac0ec` (paso 7).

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
| `lib/models/media_item.dart` | `MediaItem` (id=hash, ruta relativa, tipo, fecha, size, tags, thumbnailPath) y `DateFilter` |
| `lib/services/database.dart` | BD sqflite v1: `media`, `tags`, `media_tags`; consultas con filtros |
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
- Miniaturas en `media/thumbs/`, reutilizadas si existen.
- `video_thumbnail` se descartó: usa `jcenter()`/AGP 4.1.0 y Gradle 9 lo rechaza.
- `android.builtInKotlin=true`. El aviso KGP de `photo_manager` es un **falso positivo** del escáner de texto; compila igual.
- Bloqueo **solo con PIN**, sin huella.

## Paso 8: copia de seguridad (implementado, pendiente de prueba en móvil)

- ZIP en `getApplicationDocumentsDirectory()/backups/` con `manifest.json` (formato 1, fecha, media, tipos, etiquetas y miniaturas).
- `ZipFileEncoder` con `streamed: true`: `InputFileStream` por archivo; no se carga todo en memoria.
- Contraseña opcional: `archive` usa AES-256 (WinZip AES, clave derivada por PBKDF2). El nombre del ZIP lleva `_cifrada`.
- Importar valida el manifest, comprueba SHA-256 de cada archivo y **fusiona** con la BD (`restoreMedia` → `upsertMedia` + etiquetas); no borra nada.
- Rutas del manifest validadas contra `media/<hash>.<ext>` y `media/thumbs/<hash>.<ext>` (evita path traversal).
- `file_picker 13.x`: API nueva `FilePicker.pickFile()` (ya no `FilePicker.platform`).
- `share_plus 13.x`: API nueva `SharePlus.instance.share(ShareParams(...))`.
- Queda **probar en el móvil**: exportar sin contraseña, exportar cifrada, compartir, importar, y comprobar que los duplicados conservan etiquetas.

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

# Plan del proyecto

## Objetivo

App móvil privada estilo "booru" para guardar imágenes, vídeos y GIF en el propio móvil, etiquetarlos y filtrarlos por etiqueta, tipo y fecha. Sin servidor, sin cuenta, sin anuncios. El contenido no debe aparecer en la galería del sistema.

## Decisiones

- Todo local. Almacenamiento privado de la app (`getApplicationDocumentsDirectory()/media/`), sin usar `.nomedia`.
- Las miniaturas también vivirán dentro de la carpeta privada.
- En la BD se guardan siempre rutas RELATIVAS (`media/<hash>.jpg`), nunca absolutas.
- El nombre del archivo es el SHA-256 del contenido. Ese hash es también la clave primaria de `media`.
- Base de datos: **sqflite** (SQL visible, sin generación de código).
- Estilo de trabajo: código completo + explicación de cada bloque.
- Al desinstalar la app o resetear el móvil se pierde el almacenamiento privado: hacer copias con el paso 8.

## Base de datos (paso 3)

Archivo `gestor_multimedia.db` en `getDatabasesPath()`, versión 1.

- `media(id TEXT PK, relative_path TEXT UNIQUE, type, date INTEGER, hash, size INTEGER, thumbnail_path TEXT)`
- `tags(id INTEGER PK AUTOINCREMENT, name TEXT UNIQUE)`
- `media_tags(media_id TEXT, tag_id INTEGER, PK(media_id, tag_id), FK con ON DELETE CASCADE)`
- `PRAGMA foreign_keys = ON` e índice `media(date DESC)`.
- Al reimportar un duplicado se usa `UPDATE`, nunca `REPLACE`, para no borrar las etiquetas ya asociadas.

## Pasos

- [x] 1. Estructura del proyecto y cuadrícula
- [x] 2. Importar archivos desde la galería (copia verificada + opción de borrar originales)
- [x] 3. Base de datos SQLite + registro inicial de los archivos ya importados
- [ ] 4. Etiquetas y filtros (autocompletado, combinaciones incluir/excluir)
- [ ] 5. Visor a pantalla completa (imagen, GIF, vídeo)
- [ ] 6. Miniaturas propias (incluidas las de vídeo)
- [ ] 7. Bloqueo con PIN o huella
- [ ] 8. Exportar/importar copia de seguridad (ZIP por streaming, cifrado opcional)

## Seguridad del móvil de pruebas

Al empezar: activar Depuración USB, "Instalar vía USB" y "Depuración USB (ajustes de seguridad)"; cable en modo transferencia; aceptar el aviso solo en el PC propio.

Al terminar, en este orden: revocar autorizaciones de depuración, desactivar "Depuración USB (ajustes de seguridad)", desactivar "Instalar vía USB", desactivar Depuración USB y desconectar el cable. La versión con datos reales debe instalarse como release (`flutter build apk --release`).

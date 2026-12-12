# 📌 RETOMAR — Guía para publicar la app (aparcado)

> **Estado: RETOMAR si algún día se quiere publicar. NO ejecutar ahora.**
>
> Documento de referencia escrito el 2026-11-28. No se ha tocado código, ni la
> configuración de release, ni el repositorio. La app sigue siendo privada y
> solo se instala por USB en el móvil de pruebas.
>
> Decisión actual del usuario: **APK directo / GitHub Releases, gratis y sin
> cuentas**. La idea es **no publicar este proyecto**, sino hacerlo más adelante
> con una **copia exacta**: el original se queda para uso personal y la copia se
> publica con algunos cambios.

---

## 1. Respuesta rápida a la pregunta de coste

| Vía | ¿Hay que pagar? | Comentario |
|---|---|---|
| **GitHub Releases (APK directo)** | **No, gratis** | Cuenta gratuita, repo público y subida de APK como *asset*. Sin revisión. |
| Google Play | **Sí, 25 $ una sola vez** | Pago único por cuenta de desarrollador, no por app ni mensual. |
| Play *test interno* | Sí, requiere cuenta | Hasta 100 testers; útil antes de lanzamiento público. |
| IzzyOnDroid / F-Droid | No | Exigen licencia libre y (F-Droid) builds reproducibles. |
| Amazon / Huawei | No (cuenta gratis) | Otra tienda, otra revisión, menos audiencia. |

Un APK de Flutter pesa muy por debajo del límite de tamaño de un *asset* de
GitHub Releases, así que no hay problema de espacio.

---

## 2. La idea de la copia: punto clave

El usuario quiere **mantener el proyecto original para sí** y publicar **una
copia exacta con cambios**. Esto cambia dos decisiones respecto a publicar el
original:

1. **La copia DEBE tener otro `applicationId`.** Si la copia se publica con
   `com.example.gestor_multimedia_rrm` (el mismo que el original) y el usuario
   instala ambas en su móvil, Android las considera la misma app: se sobrescriben
   entre sí y comparten la carpeta privada `.../media/`. Con distinto ID conviven
   dos iconos y dos bibliotecas separadas.
2. **La copia parte de cero.** Su carpeta privada estará vacía; los datos del
   original no se copian solos. Si se quiere migrar algo, se exporta un ZIP desde
   Ajustes en el original y se importa en la copia (pero eso mezclaría la
   biblioteca personal con la publicada: mejor no hacerlo).

Ojo también con el nombre: conviene cambiar `label`, descripción, icono y
capturas en la copia para que no parezca la misma app.

---

## 3. Decisiones pendientes (están sin tomar)

### 3.1 `applicationId` / `namespace`

Hoy: `com.example.gestor_multimedia_rrm` en
`android/app/build.gradle.kts` (líneas 8 y 19), con un TODO.

Opciones para **la copia publicada**:

| Opción | Ejemplo | Cuándo |
|---|---|---|
| Dominio propio | `com.tudominio.gestormultimedia` | Si se tiene un dominio; la más profesional. |
| GitHub como dominio | `io.github.elrubio21091.gestormultimedia` | Sin dominio: válido, único y gratis. **Recomendada.** |
| Mantener el actual | `com.example.gestor_multimedia_rrm` | Solo si se publica el original; **no vale para la copia** por el punto 2. |

En minúsculas. Se cambian **las dos líneas** (`namespace` y `applicationId`).
Una vez publicada, cambiarlo es como sacar una app nueva: los usuarios tendrían
que reinstalar y perderían de vista su biblioteca.

### 3.2 Firma de release

Hoy la build `release` firma con la clave **debug**
(`android/app/build.gradle.kts:36`). Para APK directo funciona, pero Android
avisa de desarrollador desconocido y no hay identidad estable. Recomendación:
**crear keystore propio antes de la primera publicación**. Es gratis; lo único
crítico es no perder nunca el par `keystore + contraseñas`, porque sin él no se
pueden firmar actualizaciones.

### 3.3 Visibilidad del repo

`https://github.com/ElRubio21091/GestorMultimediaRRM` devolvió 404 al consultarlo
sin autenticar: probablemente el repo es **privado**. Para que la gente pueda
descargar los APKs, el repo de la **copia** debe ser público (o usar otro repo
público aparte). En GitHub: *Settings → General → Danger Zone → Change
repository visibility → Public*.

Comprobaciones antes de hacer público:

- `aura.jpg` está versionado: decidir si la portada es apta para publicarse.
- `android/local.properties` existe en local pero **no está en Git** ✅.
- No subir nunca keystore, `key.properties`, contraseñas, ZIPs de copia ni fotos
  personales de prueba.
- Añadir a `.gitignore` las reglas del apartado 5.

---

## 4. Checklist al retomar (en la copia)

- [ ] Hacer la copia del proyecto y crear su repo remoto propio.
- [ ] Elegir y aplicar el `applicationId` nuevo (distinto del original).
- [ ] Cambiar nombre visible (`android:label`), descripción en `pubspec.yaml`,
      icono y capturas. Quitar datos personales.
- [ ] Decidir la firma: generar keystore propio y configurar `signingConfigs`.
- [ ] Ajustar versión en `pubspec.yaml`: para una app nueva `1.0.0+1`; si se
      continúa de una versión ya instalada, subir el `+n` (por ejemplo
      `1.0.0+2`). El `versionCode` **siempre debe aumentar**.
- [ ] Comprobar `targetSdk`. Desde el 31/08/2026, Play exige API 36 para apps
      nuevas; con Flutter 3.50 `flutter.targetSdkVersion` ya suele dar 36, pero
      se verifica en el manifiesto fusionado.
- [ ] `flutter analyze`, `flutter test` y `flutter build apk --release`.
- [ ] Hacer público el repo de la copia.
- [ ] Crear tag `v1.0.0` y subir `build/app/outputs/flutter-apk/app-release.apk`
      como *asset* en GitHub Releases.
- [ ] Escribir las notas del release con las instrucciones de instalación.
- [ ] Probar descargar e instalar el APK en un móvil limpio.

### Instrucciones que llevarán las notas del release

- El usuario debe permitir «instalar aplicaciones desconocidas» desde el
  navegador o el gestor de archivos (en Xiaomi/MIUI hay avisos adicionales).
- Los archivos se quedan solo en el dispositivo del usuario: sin servidor, sin
  cuenta, sin analítica.
- Para actualizar: descargar el APK nuevo e instalar encima (mismo ID y
  `versionCode` mayor ⇒ conserva su biblioteca).
- Las actualizaciones **son manuales**. Añadir un aviso dentro de la app
  exigiría permiso `INTERNET` y una URL fija; se decide dejarlo fuera para no
  romper el diseño sin red.

---

## 5. Bloques de configuración listos (explicados)

Solo se aplican **cuando se retome la publicación**, y en la copia.

### 5.1 `.gitignore` — proteger la firma

```gitignore
# Firma de release (nunca versionar)
/android/key.properties
**/*.jks
**/*.keystore
```

**Explicación:** `key.properties` guarda contraseñas en texto plano y el
keystore es la identidad de la app; si se suben a un repo público, cualquiera
podría firmar actualizaciones. Estas tres reglas los mantienen fuera de Git.

### 5.2 Generar el keystore

Desde la raíz del proyecto:

```sh
keytool -genkeypair -v -keystore android/release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias gestor
```

**Explicación:** crea `android/release.jks` con un par RSA de 2048 bits válido
~27 años y alias `gestor`. `keytool` pedirá la contraseña del almacén y la de la
clave (pueden ser la misma). Guardar ambas en un gestor de contraseñas **fuera**
del repo.

### 5.3 `android/key.properties` (fuera de Git)

```properties
storePassword=CONTRASEÑA_DEL_KEYSTORE
keyPassword=CONTRASEÑA_DE_LA_CLAVE
keyAlias=gestor
storeFile=../release.jks
```

**Explicación:** `android/app/build.gradle.kts` lee este fichero desde
`android/`. La ruta `../release.jks` se resuelve desde `android/app/`, así que
apunta a `android/release.jks`. Los valores son los elegidos en el paso anterior.

### 5.4 `android/app/build.gradle.kts` — firma de release

Añadir los imports arriba del todo y reemplazar el bloque `release`:

```kotlin
import java.io.FileInputStream
import java.util.Properties

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}
```

**Explicación:** lee `android/key.properties` solo si existe, para que el
desarrollo diario (`flutter run`) siga funcionando sin tener la firma configurada
en cada máquina.

```kotlin
    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String
            keyPassword = keystoreProperties["keyPassword"] as String
            storeFile = file(keystoreProperties["storeFile"] as String)
            storePassword = keystoreProperties["storePassword"] as String
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
        }
    }
```

**Explicación:** define la configuración `release` con los datos del keystore y
la asigna a la build de release en lugar de la clave debug. Sustituye el bloque
actual de las líneas 32-38; el resto del fichero (`namespace`, `applicationId`,
`versionCode`, `flutter { source = "../.." }`) se deja igual salvo el ID.

### 5.5 Comandos de comprobación

```sh
flutter analyze
flutter test
flutter build apk --release
```

**Explicación:** `analyze` detecta errores estáticos, `test` ejecuta las 8
pruebas headless y `build apk --release` genera
`build/app/outputs/flutter-apk/app-release.apk`, que es el archivo que se sube a
Releases. El aviso de KGP de `photo_manager` al compilar es un falso positivo
conocido (`android.builtInKotlin=true`).

---

## 6. Si algún día se prefiere Google Play en vez de APK directo

1. Pagar **25 $** en la cuenta de desarrollador (pago único) y verificar
   identidad. Cuenta personal posterior al 13/11/2023: primer lanzamiento público
   con **test cerrado de 12 testers durante 14 días seguidos**. *Test interno*
   (hasta 100) no exige eso.
2. Subir **AAB**, no APK: `flutter build appbundle --release`.
3. `targetSdk` 36 (obligatorio desde el 31/08/2026 para apps nuevas).
4. Política de privacidad con URL pública **y enlace dentro de la app** (habría
   que añadir un apartado en Ajustes con `url_launcher`).
5. *Data safety*: fotos/vídeos leídos solo en el dispositivo, sin transmisión;
   PIN en `flutter_secure_storage`; sin anuncios ni analítica.
6. *App content*: clasificación, audiencia, email de soporte. No hace falta
   página de borrado de cuenta porque **no hay cuentas**.
7. Assets: icono 512×512, graphic 1024×500, 2 capturas mínimo (4 para
   promocionar), descripción corta/larga y categoría.
8. Decidir **gratis vs de pago antes de publicar**: una app gratis no se puede
   pasar a pago después.

---

## 7. Estado del proyecto original mientras tanto

- Sin cambios para publicación: `git status -sb` limpio, `origin/main`
  sincronizado en `7fcd9c0` (*Visor limpio, Pendientes, GIF y reglas al crear
  tags*).
- No se cambia nada del original: ni ID, ni versión, ni firma, ni visibilidad.
- Punto de control general: [RESUMEN_TACTICO.md](RESUMEN_TACTICO.md).
- Plan de funcionalidad ya implementada: [PLAN.md](PLAN.md).

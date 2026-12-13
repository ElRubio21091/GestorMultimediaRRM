# Pruebas finales de cómics

Lista para repasar en el móvil antes de cerrar la función. Cada punto indica
qué hacer y qué debe ocurrir. Las pruebas de base de datos y reglas ya se
ejecutan solas con `flutter test`.

## 1. Etiqueta y tipo

- [ ] Abre el gestor de etiquetas: existe **Cómic** con su icono y color.
- [ ] Intenta renombrarla o borrarla: la app no lo permite.
- [ ] Intenta cambiarle el tipo: no aparece «Cómic» como opción.
- [ ] En la galería, la etiqueta `comic` no aparece en filtros ni sugerencias.
- [ ] En una regla automática, «Cómic» no aparece como etiqueta extra.

## 2. Crear y listar cómics

- [ ] Desde la galería, icono de cómics: se abre la lista.
- [ ] Crea un cómic con título: aparece en la lista con 0 páginas.
- [ ] Renómbralo: el título cambia.
- [ ] Sin páginas, no aparece el botón de leer.
- [ ] La portada es la primera página visible.

## 3. Editor

- [ ] Abre un cómic y añade imágenes desde la biblioteca interna.
- [ ] El selector muestra solo imágenes y GIF, y marca «En otro cómic».
- [ ] Las imágenes del cómic actual no aparecen en el selector.
- [ ] Añade la misma imagen dos veces: no se duplica.
- [ ] Ordena las páginas arrastrando: el orden se guarda al volver.
- [ ] Quita una página: desaparece del cómic y vuelve a la galería.
- [ ] La etiqueta «Cómic» sigue puesta si la imagen está en otro cómic.
- [ ] Etiqueta una página: se abre la hoja de etiquetas.
- [ ] Crea una etiqueta nueva desde esa hoja: se ofrece configurar su regla.
- [ ] «Marcar como revisada» quita «Pendiente» de la página.
- [ ] La página mantiene «Pendiente» hasta pulsar «Revisado».

## 4. Lector

- [ ] Botón de leer en la lista y en el editor.
- [ ] Desliza para cambiar de página.
- [ ] Pellizca para ampliar y arrastra la imagen ampliada.
- [ ] Toca la pantalla: aparecen y desaparecen las barras.
- [ ] El contador muestra `página/total`.
- [ ] Un GIF se anima dentro del lector.
- [ ] Una página en papelera no aparece en el lector.

## 5. «A cómic» desde la galería

- [ ] Selecciona varias imágenes y un GIF: «A cómic» las añade al final.
- [ ] Crea un cómic nuevo al vuelo desde la hoja de destino.
- [ ] Al terminar, las imágenes dejan de verse sueltas en la galería.
- [ ] Si seleccionas un vídeo junto a imágenes, el vídeo se ignora y se avisa.
- [ ] Si seleccionas solo vídeos, no se crea nada y se avisa.

## 6. Galería, Pendientes y Papelera

- [ ] Las páginas del cómic no salen sueltas en la galería general.
- [ ] Tampoco salen en «Pendientes».
- [ ] La papelera sí puede mostrar páginas de cómic.
- [ ] Restaurar una página desde la papelera la deja dentro del cómic.
- [ ] Borrar un cómic devuelve todas sus imágenes a la galería, sin borrar
      archivos ni etiquetas de usuario.
- [ ] Las etiquetas de usuario de esas imágenes se conservan.
- [ ] Las imágenes que estaban en otro cómic conservan la etiqueta «Cómic».

## 7. Copia de seguridad

- [ ] Exporta una copia con al menos un cómic con páginas.
- [ ] Restaura esa copia en la misma instalación: no se duplican los cómics.
- [ ] Tras restaurar, el cómic conserva título, orden y páginas.
- [ ] Las páginas siguen ocultas de la galería después de restaurar.
- [ ] Las etiquetas de las páginas se conservan.
- [ ] Una copia antigua (sin cómics) se restaura sin errores.

## 8. Regresiones generales

- [ ] Importar imágenes nuevas sigue funcionando.
- [ ] El visor normal de la galería abre imágenes y vídeos.
- [ ] Selección múltiple: etiquetar, quitar etiquetas (incluida «Pendiente») en la misma hoja, papelera, a galería y revisado.
- [ ] El bloqueo por PIN sigue activo tras cerrar y abrir la app.
- [ ] No se ha desinstalado la app: los archivos privados siguen ahí.

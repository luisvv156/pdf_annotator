# Requerimientos del Proyecto PDF Annotator

Este documento consolida los requerimientos funcionales y no funcionales del proyecto, con base en la implementación actual y en las especificaciones solicitadas.

## 📌 Requerimientos Funcionales (RF)

### Módulo 1: Gestión de Biblioteca de PDFs

| ID | Requerimiento | Descripción |
|----|---------------|-------------|
| RF-01 | Escaneo de PDFs | La aplicación debe escanear automáticamente las carpetas comunes del dispositivo (Descargas, Documentos, etc.) en busca de archivos PDF. |
| RF-02 | Agregar PDF manualmente | El usuario debe poder seleccionar archivos PDF manualmente desde el sistema de archivos para agregarlos a la biblioteca. |
| RF-03 | Listar PDFs | La aplicación debe mostrar todos los PDFs disponibles en una lista o cuadrícula, con su nombre, tamaño, número de páginas y última página leída. |
| RF-04 | Búsqueda de PDFs | El usuario debe poder buscar PDFs por nombre dentro de la biblioteca. |
| RF-05 | Eliminar PDFs | El usuario debe poder eliminar un PDF de la biblioteca (sin borrar el archivo original). |
| RF-06 | Vista de biblioteca | La aplicación debe permitir alternar entre vista de lista y vista de cuadrícula. |
| RF-07 | Estadísticas | La aplicación debe mostrar estadísticas básicas como total de libros, anotaciones y marcadores. |
| RF-08 | Favoritos | El usuario debe poder marcar un PDF como favorito para acceso rápido. |
| RF-09 | Categorías | El usuario debe poder asignar una categoría a cada PDF para organizarlos. |

### Módulo 2: Lector de PDF

| ID | Requerimiento | Descripción |
|----|---------------|-------------|
| RF-10 | Visor de PDF | La aplicación debe renderizar archivos PDF con soporte para zoom, desplazamiento y navegación por páginas. |
| RF-11 | Navegación por gestos | El usuario debe poder cambiar de página mediante deslizamiento horizontal. |
| RF-12 | Zoom con gestos | El usuario debe poder hacer zoom mediante gestos de pellizco y doble tap. |
| RF-13 | Modo oscuro | La aplicación debe ofrecer un modo oscuro para el visor de PDF. |
| RF-14 | Guardar última página | La aplicación debe recordar la última página leída de cada PDF y abrirla automáticamente al reabrir el documento. |
| RF-15 | Controles de navegación | El usuario debe poder navegar entre páginas usando botones de anterior/siguiente en el menú superior. |
| RF-16 | Ir a página | El usuario debe poder ingresar un número de página específico para saltar directamente. |

### Módulo 3: Anotaciones

| ID | Requerimiento | Descripción |
|----|---------------|-------------|
| RF-17 | Selección de texto | El usuario debe poder seleccionar texto dentro del PDF arrastrando sobre él. |
| RF-18 | Resaltado de texto | El usuario debe poder resaltar el texto seleccionado con un color personalizable. |
| RF-19 | Subrayado de texto | El usuario debe poder subrayar el texto seleccionado con un color personalizable. |
| RF-20 | Selector de color | El usuario debe poder elegir entre varios colores para sus anotaciones. |
| RF-21 | Notas flotantes | El usuario debe poder agregar notas flotantes en cualquier parte del PDF mediante un tap prolongado. |
| RF-22 | Ver notas | El usuario debe poder ver el contenido de una nota tocando el icono correspondiente. |
| RF-23 | Editar notas | El usuario debe poder editar el contenido de una nota existente. |
| RF-24 | Eliminar anotaciones | El usuario debe poder eliminar anotaciones individuales. |
| RF-25 | Listar anotaciones | El usuario debe poder ver todas las anotaciones de un libro en una pantalla dedicada, con filtros por tipo, color y rango de páginas. |
| RF-26 | Exportar anotaciones | El usuario debe poder exportar todas sus anotaciones como texto (TXT, Markdown, CSV) para compartirlas. |

### Módulo 4: Marcadores

| ID | Requerimiento | Descripción |
|----|---------------|-------------|
| RF-27 | Agregar marcador | El usuario debe poder marcar una página tocando el icono de estrella en el menú superior. |
| RF-28 | Eliminar marcador | El usuario debe poder eliminar un marcador existente. |
| RF-29 | Editar marcador | El usuario debe poder editar el título y descripción de un marcador. |
| RF-30 | Listar marcadores | El usuario debe poder ver todos los marcadores de un libro en una pantalla dedicada y navegar a la página correspondiente al tocarlos. |

### Módulo 5: Búsqueda dentro del PDF

| ID | Requerimiento | Descripción |
|----|---------------|-------------|
| RF-31 | Buscar texto | El usuario debe poder buscar palabras o frases dentro del PDF actual. |
| RF-32 | Navegar resultados | El usuario debe poder navegar entre las coincidencias encontradas (anterior/siguiente). |
| RF-33 | Contador de resultados | La aplicación debe mostrar el número de coincidencias y la posición actual. |

### Módulo 6: Preferencias y Personalización

| ID | Requerimiento | Descripción |
|----|---------------|-------------|
| RF-34 | Tema de la aplicación | El usuario debe poder cambiar entre tema claro, oscuro o seguir el tema del sistema. |
| RF-35 | Persistencia de preferencias | La aplicación debe recordar las preferencias del usuario (modo de vista, tema) entre sesiones. |

## ⚙️ Requerimientos No Funcionales (RNF)

### Rendimiento

| ID | Requerimiento | Descripción |
|----|---------------|-------------|
| RNF-01 | Tiempo de carga | La aplicación debe cargar un PDF de hasta 50 MB en menos de 3 segundos. |
| RNF-02 | Consumo de memoria | El visor debe optimizar el uso de memoria, cargando solo las páginas necesarias. |
| RNF-03 | Fluidez | La navegación entre páginas debe ser fluida, sin retrasos perceptibles (mínimo 60 fps). |
| RNF-04 | Optimización de consultas | Las consultas a la base de datos deben ejecutarse en menos de 100 ms, utilizando índices para acelerar búsquedas. |
| RNF-05 | Uso de CPU | La generación de portadas y el escaneo de carpetas deben realizarse en segundo plano para no bloquear la interfaz de usuario. |

### Usabilidad

| ID | Requerimiento | Descripción |
|----|---------------|-------------|
| RNF-06 | Interfaz intuitiva | La interfaz debe ser fácil de usar, con iconos reconocibles y retroalimentación visual para todas las acciones. |
| RNF-07 | Instrucciones | La aplicación debe mostrar instrucciones básicas para el uso de gestos (tocar, mantener, arrastrar). |
| RNF-08 | Accesibilidad | Los textos deben tener tamaño legible y contraste adecuado (mínimo 4.5:1). |
| RNF-09 | Tamaño de los botones | Los botones táctiles deben tener un área mínima de 48x48 píxeles para facilitar la interacción. |

### Seguridad y Privacidad

| ID | Requerimiento | Descripción |
|----|---------------|-------------|
| RNF-10 | No modificación de originales | La aplicación NUNCA debe modificar los archivos PDF originales; todas las anotaciones se almacenan en una base de datos local. |
| RNF-11 | Almacenamiento local | Todas las anotaciones deben persistirse localmente en el dispositivo mediante SQLite. |
| RNF-12 | Permisos | La aplicación solo debe solicitar permisos estrictamente necesarios (lectura de almacenamiento para acceder a PDFs). |

### Portabilidad y Compatibilidad

| ID | Requerimiento | Descripción |
|----|---------------|-------------|
| RNF-13 | Plataformas | La aplicación debe funcionar en Android (versión 8.0 o superior) y Linux desktop. |
| RNF-14 | Tamaño de pantalla | La interfaz debe adaptarse a diferentes tamaños de pantalla (teléfonos y tablets) utilizando layouts responsivos. |
| RNF-15 | Orientación | La aplicación debe soportar orientación vertical y horizontal en todas las pantallas. |

### Mantenibilidad

| ID | Requerimiento | Descripción |
|----|---------------|-------------|
| RNF-16 | Código modular | El código debe estar organizado en módulos separados (modelos, vistas, servicios, utilidades) para facilitar el mantenimiento. |
| RNF-17 | Documentación | El código debe incluir comentarios y documentación básica de las funciones principales. |
| RNF-18 | Escalabilidad | La arquitectura debe permitir agregar nuevas funcionalidades (como sincronización en la nube) sin afectar las existentes. |

### Persistencia

| ID | Requerimiento | Descripción |
|----|---------------|-------------|
| RNF-19 | Integridad de datos | La aplicación debe mantener la integridad de los datos incluso si se cierra inesperadamente (transacciones atómicas). |
| RNF-20 | Copia de seguridad | La base de datos debe poder respaldarse fácilmente (por ejemplo, exportando el archivo `.db`). |

### Internacionalización

| ID | Requerimiento | Descripción |
|----|---------------|-------------|
| RNF-21 | Idiomas | La interfaz debe estar preparada para soportar múltiples idiomas (actualmente español, pero con posibilidad de añadir inglés). |

## ✅ Mapeo rápido de implementaciones actuales

- `lib/database/database_helper.dart`: cubre RF-03, RF-04, RF-05, RF-07, RF-08, RF-09, RF-14, RF-25, RF-27 a RF-30, RNF-04, RNF-10, RNF-11, RNF-19.
- `lib/models/*`: estructuras de datos y serialización.
- `lib/screens/*` y `lib/widgets/*`: probablemente cubren resto de UI y navegación.

## 📌 Pasos siguientes recomendados

1. Validar y completar módulos faltantes (escaneo, importación manual, gestos, exportación).  
2. Añadir pruebas unitarias/integración para cada RF.  
3. Implementar métricas de rendimiento para RNF.

---

> Este archivo se generó automáticamente a petición para hacer trazabilidad de todos los requerimientos en el proyecto.

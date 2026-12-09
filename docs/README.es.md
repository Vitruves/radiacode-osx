# Radiactive para macOS

**Un banco completo de espectrometría gamma para el Radiacode RC-103, nativo en el Mac.** Conecta el detector por USB y lee en directo la tasa de dosis y el espectro, pon nombre a los isótopos, busca la traza de un nucleido con verdaderos límites de detección y sigue su cadena de desintegración. Sencilla en la pantalla principal, con las herramientas avanzadas a un clic.

<p align="center"><a href="https://github.com/Vitruves/radiactive-osx/releases/latest/download/Radiactive.dmg"><img src="https://img.shields.io/badge/Descargar-Radiactive%20para%20macOS-0a84ff?style=for-the-badge&logo=apple&logoColor=white" alt="Descargar Radiactive para macOS" height="56"></a></p>

<p align="center"><b><a href="https://github.com/Vitruves/radiactive-osx/releases/latest/download/Radiactive.dmg">Radiactive.dmg</a></b> · versión 2.1.1 · macOS 14 o posterior · Apple Silicon e Intel · 6 MB · <a href="https://github.com/Vitruves/radiactive-osx/releases">todas las versiones</a></p>

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white) ![Swift 5.10+](https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white) ![Version 2.1.1](https://img.shields.io/badge/version-2.1.1-2ea44f) ![Radiacode RC-103](https://img.shields.io/badge/device-Radiacode%20RC--103-f5a623) ![USB](https://img.shields.io/badge/connection-USB-8e8e93) ![App: English, Français](https://img.shields.io/badge/app-English%20%C2%B7%20Fran%C3%A7ais-0a84ff)

[English](../README.md) · [Français](README.fr.md) · [Deutsch](README.de.md) · **Español** · [Italiano](README.it.md) · [日本語](README.ja.md)

![Modo Measure: tasa de dosis, tasa de recuento y espectro gamma de una fuente de uranio, con el fondo restado](screenshots/measure.png)

> «Radiacode» es una marca de su fabricante. Esta app es independiente y no está publicada ni avalada por él.

La interfaz de la app está en inglés y en francés; por eso los menús y botones se citan aquí con sus nombres en inglés.

## Instalación

1. **Descarga** [Radiactive.dmg](https://github.com/Vitruves/radiactive-osx/releases/latest/download/Radiactive.dmg), ábrelo y arrastra Radiactive a Aplicaciones.
2. **Primer arranque.** La app está firmada pero no certificada por Apple, así que macOS la bloquea una vez. Ábrela, cierra el aviso y ve a Ajustes del Sistema › Privacidad y seguridad para pulsar **Abrir igualmente**. En Terminal, `xattr -dr com.apple.quarantine /Applications/Radiactive.app` hace lo mismo.
3. Después, conecta el aparato. Si no se detecta:
   - Usa un cable USB **de datos**. Muchos cables USB-C solo cargan, y entonces el aparato nunca se detecta.
   - Apaga el Bluetooth del teléfono emparejado con el aparato, o cierra su app: dos lectores se reparten las medidas y cada uno recibe solo una parte.
   - Cierra cualquier otra aplicación que use el aparato: solo una puede abrirlo por USB a la vez.

## Qué hace

La barra de herramientas cambia entre cuatro modos (⌘1 a ⌘4). La ayuda integrada explica cada medida y cada cálculo (⌘?).

### Measure (Medida)

- Tasa de dosis (µSv/h, µR/h), tasa de recuento (cps, cpm) y dosis en el detector durante la sesión, con media y máximo.
- Espectro gamma en keV, acumulado o de los últimos segundos, en escala lineal, de raíz cuadrada o logarítmica.
- Fuentes reconocidas nombradas con palabras llanas, clasificadas de improbable a muy probable.
- Muestras: empezar de cero sin borrar el aparato, pausa, duración fija, guardar y reabrir, informe en texto plano.
- Emisión α y β deducida de la cadena de desintegración de la fuente reconocida, con una actividad estimada.

### Analysis (Análisis)

- Búsqueda de picos e identificación de isótopos con una biblioteca de 47 fuentes, con la intensidad esperada y medida línea por línea.
- Parte de cada nucleido, candidatos descartados con su motivo, artefactos de una línea fuerte nombrados como tales.
- Fondo superpuesto o restado; cada pico indica si viene de la muestra o del fondo.
- Espectrograma (puntos o mapa de calor), historial de la tasa de dosis, continuo, suavizado, afinado de picos, zoom, líneas de referencia.
- Descomposición del espectro sobre tus propias fuentes de referencia.
- Exportación a CSV, N42.42 y SPE del OIEA.

![Modo Analysis: espectro, espectrograma, historial y panel de identificación](screenshots/analysis.png)

### Detection (Detección)

- Búsqueda dirigida de un nucleido, incluso como traza: cada línea ajustada con la forma de pico del detector, líneas combinadas en un solo veredicto.
- Umbral de decisión y límite de detección de Currie, mejor estimación, intervalo del 95 % y límite superior ISO 11929.
- Parte del ruido que aporta el fondo, y tiempo que falta para que la señal cruce el umbral.
- Reconocimiento rápido de una fuente fuerte en unas decenas de segundos.

![Modo Detection: líneas ajustadas y límites de Currie para el uranio-235](screenshots/detection.png)

### Nuclides (Nucleidos)

- Cadenas de desintegración con periodos y líneas gamma, miembros vistos en el espectro y miembros deducidos.
- Actividad en el tiempo según las ecuaciones de Bateman, y una calculadora de actividad.
- Nucleido elegido en una tabla periódica.

![Modo Nuclides: la cadena de desintegración del radón-222, con los miembros vistos en el espectro](screenshots/nuclides.png)

### Aparato y app

- Identidad, batería, temperatura, calibración y registro de eventos del aparato.
- Sonido, vibración, pantalla, unidades y umbrales de alarma ajustados desde el Mac; puesta a cero del espectro y de la dosis, cada una con confirmación.
- Inglés y francés, apariencia clara y oscura, cuatro temas de espectro.

## Bajo el capó: los algoritmos

Todo el análisis está en `RadiacodeKit`, una biblioteca sin interfaz, cubierta por 118 pruebas.

| Tarea | Método |
| --- | --- |
| **Búsqueda de picos** | Perfil de significación sobre un continuo local lineal, umbral a 5, 4 o 3 σ, centroide iterativo. |
| **Identificación de isótopos** | Emparejamiento voraz de picos con líneas de la biblioteca, con picos reclamados; una fuente de varias líneas debe aparecer en dos picos distintos; cuatro niveles de confianza. |
| **Cribado de fuentes** | Todas las líneas de cada fuente ajustadas como plantilla por mínimos cuadrados ponderados con varianzas de Poisson; las líneas que el detector no separa se ajustan como un solo grupo. |
| **Detección de trazas** | Ajustes gaussianos sobre un continuo local lineal, picos vecinos ajustados juntos, combinación de Stouffer ponderada de las líneas. |
| **Límites de detección** | L<sub>C</sub> y L<sub>D</sub> de Currie; límites característicos ISO 11929 para una magnitud que no puede ser negativa. |
| **Fondo** | El recuento se detiene solo cuando cada banda de energía significativa alcanza la precisión elegida; cada línea ajustada en los dos espectros y comparada a 3 σ. |
| **Continuo** | SNIP (recorte iterativo no lineal de picos, sensible a la estadística). |
| **Afinado de picos** | Deconvolución de Richardson-Lucy con la respuesta gaussiana del detector, solo para la visualización. |
| **Calibración en energía** | Afinada sobre las líneas identificadas y comprobada cada 20 s; aplicada a la visualización, nunca escrita en el aparato. |
| **Resolución** | Anchura de pico medida en líneas aisladas mediante un barrido de χ², frente al 8,4 % a 662 keV por defecto. |
| **Reconocimiento de forma** | Cociente de verosimilitud en 48 bandas de energía de anchura ∝ √E frente a espectros de referencia medidos: medidas RC-101 del SÚRO, 36 espectros del Open Gamma Project y los tuyos. |
| **Descomposición** | Mínimos cuadrados no negativos (Lawson-Hanson) sobre tus espectros de referencia y el fondo. |
| **Artefactos e indicios** | Retrodispersión, borde Compton y picos de escape de una línea fuerte; rayos X acompañantes; indicio de uranio por el desplazamiento del pico X. |
| **Desintegración** | Ecuaciones de Bateman a lo largo de la cadena; α y β por desintegración para una cadena en equilibrio. |

## Medir una muestra: quitar el fondo

Sin ninguna muestra, el detector ya cuenta: descendientes del radón del aire, potasio-40 y torio de las paredes y del suelo, rayos cósmicos y una débil radiactividad del propio aparato. Para ver lo que aporta un objeto, registra primero ese fondo.

1. **Fondo.** Aleja todas las muestras y luego ve al menú Background › Measure the background. La app pone el espectro a cero, cuenta y guarda la referencia por sí sola.
2. **Muestra.** Colócala contra la parte trasera del aparato, en la marca del cristal, e inicia «Measure a sample»: el espectro vuelve a empezar de cero, con el fondo restado.
3. **Resultado.** Los picos que quedan proceden de la muestra.

El fondo puede contarse durante un tiempo fijo (de 10 min a 12 h) o **hasta la estabilidad** («Until stable»), la opción por defecto: la app se detiene sola cuando la tasa de recuento de cada banda de energía significativa se conoce con la precisión elegida, y muestra el tiempo restante estimado. La exigencia se ajusta en Settings › Measure:

| Exigencia | Precisión por banda | Duración mínima | Típico en interior | Para |
| --- | --- | --- | --- | --- |
| Fast (rápida) | 10 % | 5 min | unos 6 min | Una muestra claramente activa |
| Standard (por defecto) | 5 % | 10 min | unos 25 min | El uso habitual |
| Precise (precisa) | 2,5 % | 30 min | 1 h 35 aprox. | Líneas débiles y trazas |

Un espectro ya acumulado en el aparato también puede guardarse como fondo (Background › Use the current spectrum as background).

Una vez guardado el fondo:

- Se **superpone** en gris bajo el espectro, o se **resta** para mostrar las cuentas netas; la identificación y la detección trabajan entonces con el espectro neto.
- Cada pico indica si procede de la muestra, de la muestra y del fondo, o solo del fondo. La línea se ajusta por separado en los dos espectros y las tasas se comparan a 3 σ.
- El modo Detection muestra qué parte del ruido aporta el fondo: por encima de la mitad, alargar el fondo ayuda más que alargar la medida.
- Se conserva entre un inicio y otro, hasta que se sustituye o se borra.

Mide el fondo en el mismo lugar y en la misma posición que la muestra, poco antes o poco después: el radón varía de una hora a otra y de una habitación a otra. Para una traza, cuenta el fondo al menos tanto tiempo como la muestra.

**Ejemplo: el uranio.** Las líneas más intensas de un mineral de uranio son las del plomo-214 y del bismuto-214 (295, 352, 609, 1120, 1764 keV), que son también las del radón del aire de la habitación: solo un fondo guardado dice qué parte corresponde a la muestra. El uranio purificado (vidrio de uranio, esmaltes, uranio empobrecido) carece de esos descendientes y muestra en su lugar el torio-234 (63 y 93 keV), el uranio-235 (186 keV) y una línea débil del protactinio-234m a 1001 keV.

## Límites

- La identificación compara líneas; no es un dictamen pericial. Ninguna decisión de salud o de seguridad debe basarse en ella.
- Las actividades en becquerelios son solo órdenes de magnitud: se basan en una curva de eficiencia estimada, no en datos del fabricante, y no se han contrastado con una fuente de actividad conocida.
- Desarrollada y probada con un RC-103. Los ajustes del aparato se escriben con los comandos de la biblioteca de referencia y no se han probado todos en cada firmware. La app nunca escribe la calibración ni el firmware.

## Desarrollo

Para compilar hace falta Xcode (Swift 5.10+). `Scripts/build-app.sh` construye `Radiactive.app` para Apple Silicon e Intel, `Scripts/make-dmg.sh` la empaqueta en `Radiactive.dmg`, y `./bump_version.sh major|minor|patch|X.Y.Z` actualiza la versión en la app y en los README. `swift run Radiactive` inicia la app (en francés, el idioma de las cadenas del código fuente); `swift test` ejecuta las pruebas.

- `Sources/RadiacodeKit`: transporte USB, protocolo del aparato y análisis, sin interfaz.
- `Sources/Radiactive`: la app SwiftUI.
- `Tests/RadiacodeKitTests`: pruebas de la biblioteca.
- `Resources`: icono y traducciones.

## Créditos

El protocolo USB se ha portado desde la biblioteca Python [radiacode](https://github.com/cdump/radiacode) de Maxim Andreev, bajo licencia MIT (véase [`LICENSES/radiacode-MIT.txt`](../LICENSES/radiacode-MIT.txt)).

Espectros de referencia: medidas RC-101 de Jan Helebrant, SÚRO (Instituto Nacional de Protección Radiológica, Praga), [CC BY-SA 4.0](https://github.com/juhele/opengeodata/tree/master/amateur_spectrometry/_SURO_data); [Gamma Spectrum Database](https://github.com/OpenGammaProject/Gamma-Spectrum-Database) del Open Gamma Project, GPLv3 (la licencia y los archivos originales van dentro de la app).

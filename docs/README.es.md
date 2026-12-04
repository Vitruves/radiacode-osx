# Radiacode para macOS

Una app nativa de macOS para el espectrómetro gamma Radiacode RC-103, conectado por USB. Sencilla en la pantalla principal, con las herramientas avanzadas a un clic en la barra de herramientas y la barra de menús.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white) ![Swift 5.10+](https://img.shields.io/badge/Swift-5.10%2B-F05138?logo=swift&logoColor=white) ![Version 1.0.0](https://img.shields.io/badge/version-1.0.0-2ea44f) ![Radiacode RC-103](https://img.shields.io/badge/device-Radiacode%20RC--103-f5a623) ![USB](https://img.shields.io/badge/connection-USB-8e8e93) ![App: English, Français](https://img.shields.io/badge/app-English%20%C2%B7%20Fran%C3%A7ais-0a84ff)

[English](../README.md) · [Français](README.fr.md) · [Deutsch](README.de.md) · **Español** · [Italiano](README.it.md) · [日本語](README.ja.md)

![Modo Measure: tasa de dosis, tasa de recuento y espectro gamma de una fuente de uranio, con el fondo restado](screenshots/measure.png)

> «Radiacode» es una marca de su fabricante. Esta app es independiente y no está publicada ni avalada por él.

La interfaz de la app está en inglés y en francés; por eso los menús y botones se citan aquí con sus nombres en inglés.

## Primeros pasos

Requiere macOS 14 o posterior y Xcode o las Command Line Tools (Swift 5.10+).

```
Scripts/build-app.sh
open Radiacode.app
```

Después, conecta el aparato. Si no se detecta:

- Usa un cable USB **de datos**. Muchos cables USB-C solo cargan, y entonces el aparato nunca se detecta.
- Apaga el Bluetooth del teléfono emparejado con el aparato, o cierra su app: dos lectores se reparten las medidas y cada uno recibe solo una parte.
- Cierra cualquier otra aplicación que use el aparato: solo una puede abrirlo por USB a la vez.

## Los cuatro modos

La barra de herramientas cambia entre cuatro modos (⌘1 a ⌘4). La ayuda integrada explica cada medida y cada cálculo (⌘?).

### Measure (Medida)

- Tasa de dosis (µSv/h, µR/h), tasa de recuento (cps, cpm) y dosis en el detector durante la sesión (µSv), en directo.
- Espectro gamma en keV, acumulado o de los últimos segundos, en escala lineal, de raíz cuadrada o logarítmica.
- Fuentes reconocidas nombradas con claridad, clasificadas de improbable a muy probable.

### Analysis (Análisis)

- Búsqueda de picos, identificación de isótopos con una biblioteca de 47 fuentes y la parte de cada nucleido.
- Fondo superpuesto o restado; cada pico indica si procede de la muestra o del fondo.
- Continuo SNIP, suavizado, zoom, líneas de referencia, espectrograma (puntos o mapa de calor), historial de la tasa de dosis, exportación CSV.
- Calibración en energía corregida con las líneas identificadas, solo durante la sesión.

![Modo Analysis: espectro, espectrograma, historial y panel de identificación](screenshots/analysis.png)

### Detection (Detección)

- Búsqueda dirigida de un nucleido, incluso en trazas: cada línea se ajusta con la forma de pico del detector, las líneas se combinan y el veredicto se da con el umbral de decisión y el límite de detección de Currie.
- Reconocimiento rápido de una fuente intensa en unas decenas de segundos.

![Modo Detection: líneas ajustadas y límites de Currie para el uranio-235](screenshots/detection.png)

### Nuclides (Nucleidos)

- Cadenas de desintegración con periodos de semidesintegración y líneas gamma, miembros vistos en el espectro y miembros deducidos de ellos.
- Actividad en el tiempo según las ecuaciones de Bateman y una calculadora de actividad.
- Nucleido elegido en una tabla periódica.

![Modo Nuclides: la cadena de desintegración del radón-222, con los miembros vistos en el espectro](screenshots/nuclides.png)

### Aparato y app

- Identidad, batería, temperatura, calibración y registro de eventos del aparato.
- Sonido, vibración, pantalla, unidades y umbrales de alarma ajustados desde el Mac; puesta a cero del espectro y de la dosis, cada una con confirmación.
- Inglés y francés, apariencia clara y oscura, cuatro temas de espectro.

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
- La app no calcula actividades en becquerelios: haría falta la eficiencia absoluta del detector.
- Desarrollada y probada con un RC-103. Los ajustes del aparato se escriben con los comandos de la biblioteca de referencia y no se han probado todos en cada firmware. La app nunca escribe la calibración ni el firmware.

## Desarrollo

`swift run Radiacode` inicia la app (en francés, el idioma de las cadenas del código fuente); `swift test` ejecuta las pruebas.

- `Sources/RadiacodeKit`: transporte USB, protocolo del aparato y análisis, sin interfaz.
- `Sources/Radiacode`: la app SwiftUI.
- `Tests/RadiacodeKitTests`: pruebas de la biblioteca.
- `Resources`: icono y traducciones.

## Créditos

El protocolo USB se ha portado desde la biblioteca Python [radiacode](https://github.com/cdump/radiacode) de Maxim Andreev, bajo licencia MIT (véase [`LICENSES/radiacode-MIT.txt`](../LICENSES/radiacode-MIT.txt)).

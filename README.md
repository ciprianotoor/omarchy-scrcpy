# Android Control para Omarchy

Widget de la barra de Omarchy para detectar dispositivos Android, abrir
[`scrcpy`](https://github.com/Genymobile/scrcpy) y configurar la conexión USB o
inalámbrica.

## Requisitos

- Omarchy con soporte para plugins del shell y una sesión gráfica activa.
- `scrcpy` y Android Debug Bridge (`adb`). En Arch/Omarchy, instala ambos con:
  `omarchy pkg add scrcpy` (`android-tools` se instala como dependencia).
- Android 5.0/API 21 o posterior.
- Para USB: activa **Opciones de desarrollador → Depuración USB**, conecta el
  cable y acepta el diálogo de autorización en el teléfono.
- Para Wi-Fi: ambos dispositivos deben estar en la misma red. Android 11 o
  posterior requiere emparejar con el código de **Depuración inalámbrica**.
  También está disponible el modo TCP/IP clásico, activado primero por USB.

ADB necesita autorización en Android. Este plugin no intenta saltarse el PIN,
patrón ni biometría del teléfono.

## Instalación

```sh
omarchy pkg add scrcpy
omarchy plugin add https://github.com/ciprianotoor/omarchy-scrcpy.git --enable
omarchy bar put cipriano.scrcpy --section right
```

Pulsa **ADB** en la barra para abrir el widget. Conecta el teléfono por USB y
acepta la autorización; el dispositivo aparecerá en la lista. Pulsa **Abrir
scrcpy** para duplicar y controlar su pantalla.

### Conexión inalámbrica

En Android 11+, abre **Opciones de desarrollador → Depuración inalámbrica →
Emparejar dispositivo con código de emparejamiento**. En el widget, introduce
la dirección `IP:puerto` de emparejamiento y el código, y pulsa **Emparejar**.
Luego reemplaza el puerto por el de conexión que muestra la pantalla principal
de Depuración inalámbrica y pulsa **Conectar**.

Para el modo TCP/IP clásico, conecta por USB, pulsa **Activar Wi-Fi**, consulta
la IP del teléfono e introduce `IP:5555` en el widget.

## Ajustes y detección de pantalla

En **ADB → Ajustes**, el plugin consulta `adb shell wm size` y
`adb shell wm density` del dispositivo autorizado. Calcula el ancho menor en
dp (`px × 160 / dpi`): **600 dp o más** se clasifica como tableta; menos, como
teléfono.

La recomendación es un límite de `1080` para teléfonos o `1440` para tabletas,
reducido si supera el lado más largo de la resolución física. Si la pantalla es
menor que las opciones disponibles, recomienda la resolución original. La
recomendación se muestra antes de aplicarla; no cambia el ajuste hasta pulsar
**Usar límite recomendado**.

También se pueden configurar manualmente el límite de resolución, bitrate,
FPS máximo, pantalla completa, mantener el teléfono activo y audio. Las
preferencias se guardan en la configuración de la barra y se aplican al próximo
inicio de scrcpy.

## Licencia

MIT. Consulta [LICENSE](LICENSE).

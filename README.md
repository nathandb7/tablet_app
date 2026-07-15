# Restaurant Tablet APK

APK propia para tablets Android del restaurante. No depende de Fully Kiosk Browser ni de otra app externa.

## Que hace

- Escanea el QR generado en Laravel desde `Admin > Mesas y tablets`.
- Abre la vista de mesa dentro de una WebView propia.
- Guarda la URL segura de la mesa en el dispositivo.
- Al reiniciar la app vuelve directo a la mesa configurada.
- Mantiene pantalla encendida.
- Bloquea el boton atras dentro de la app.
- Intenta activar modo inmersivo y `LockTask` de Android.
- Bloquea navegacion fuera del dominio del restaurante, salvo dominios de Mercado Pago.

## Importante sobre kiosco real

La app ya es propia y no depende de Fully Kiosk. Aun asi, Android no permite que una app comun bloquee Home/Recientes al 100% sin configuracion del sistema.

Para bloqueo fuerte hay que instalar esta APK como app permitida en `LockTask` o como `Device Owner` del dispositivo. Eso se puede hacer con Android/ADB o provisioning del fabricante/MDM propio, sin usar Fully Kiosk.

Sin Device Owner, la app queda en pantalla completa e intenta `startLockTask()`, pero Android puede pedir confirmacion o permitir salir con acciones del sistema.

## Kiosco fuerte con Android Device Owner

En una tablet reseteada de fabrica, con USB debugging habilitado, instalar la APK y ejecutar:

```bash
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb shell dpm set-device-owner com.thecompany.restaurant.tablet_app/.RestaurantDeviceAdminReceiver
```

Luego abrir `Restaurant Tablet`. La app se agrega a `LockTask` y entra en modo kiosco con Android, sin Fully Kiosk.

Para salir durante pruebas:

```bash
adb shell dpm remove-active-admin com.thecompany.restaurant.tablet_app/.RestaurantDeviceAdminReceiver
```

## Desarrollo

```bash
cd tablet_app
flutter pub get
flutter test
flutter analyze
flutter build apk --debug
```

APK debug:

```text
tablet_app/build/app/outputs/flutter-apk/app-debug.apk
```

Build release:

```bash
flutter build apk --release
```

## Configuracion de una tablet

1. Instalar la APK en la tablet Android.
2. Abrir `Restaurant Tablet`.
3. En Laravel, ir a `Admin > Mesas y tablets`.
4. Tocar `Configurar tablet` o el boton `QR` de una tablet existente.
5. Escanear el QR con la APK.
6. La app abre la mesa y queda configurada para futuros arranques.

## Reset

Desde el menu de tres puntos de la APK:

- `Recargar mesa`
- `Escanear QR`
- `Borrar configuracion`

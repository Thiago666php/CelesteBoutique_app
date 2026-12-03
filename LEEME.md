# Celeste Boutique — App móvil (Flutter) + API

La app usa **la misma base de datos `bd-celeste`** que el sistema Laravel.
Lo que se vende o se ajusta en la app aparece en la web y al revés (la app
recarga sola cada 15 s; también puedes deslizar hacia abajo para recargar).

```
sistema-boutique-app/
├── api/          ← API JSON en PHP que lee y escribe en bd-celeste
├── lib/          ← código de la app Flutter
└── android/, linux/
```

## 0. En internet (Wasmer) — recomendado

- **Web:** https://celeste-boutique.wasmer.app
- **App Android:** instala `CelesteBoutique.apk`; se conecta sola a la
  dirección pública (funciona con datos móviles o cualquier wifi).
- Base MySQL administrada por Wasmer (región fr-roub1); las fotos nuevas se
  guardan en un volumen persistente (`/data/fotos`).
- Para publicar cambios: `./publicar_wasmer.sh` (arma la carpeta
  `despliegue/` sin claves locales y ejecuta `wasmer deploy`).
- Panel: https://wasmer.io/apps/angelnicolasabrilq/celeste-boutique (ahí
  está el botón *DB Explorer* para ver la base).

## 1. Encender todo (un solo comando)

```bash
cd ~/Proyectos/sistema-boutique-app && ./iniciar.sh
```

- La primera vez crea la base de la app (MariaDB propio en el puerto 3307,
  carpeta `datos-bd/`) a partir de `~/Vídeos/vase.sql`, agrega un usuario por
  rol y crea `api/config.local.php`. No toca tu MariaDB del sistema (3306).
- Luego enciende la API en el puerto 8000 **en segundo plano** (puedes cerrar
  la terminal) y te muestra las direcciones que sirven para la app.
  `./detener.sh` apaga todo. Después de reiniciar el PC, vuelve a ejecutar
  `./iniciar.sh`.
- **Firewall:** tu PC tiene `ufw` activo. Para que el celular llegue a la
  API, ejecuta una sola vez: `sudo ufw allow 8000/tcp`.

### Versión web (navegador)

Con `./iniciar.sh` encendido, abre en el navegador **http://localhost:8000**
(en este PC) o `http://IP-DEL-PC:8000` desde otro equipo de la red. Es la
misma app, con los mismos usuarios y datos.

### En el celular

La app se conecta sola: busca el sistema en la wifi en segundo plano y no
muestra direcciones ni datos del servidor. Si hiciera falta configurarlo a
mano, **mantén presionado el logo** del login (opción oculta para el
administrador).

### Usuarios de acceso

Hay un usuario por rol: `admin@celeste.app`, `cajero@celeste.app` y
`bodega@celeste.app`. **Las contraseñas no se guardan en este repositorio**:
`./iniciar.sh` las genera y las muestra la primera vez (o puedes fijarlas con
`CLAVE_ADMIN=... CLAVE_CAJERO=... CLAVE_BODEGA=... ./iniciar.sh`). Cámbialas
desde la app en Admin → Usuarios.

Los usuarios que ya venían en `vase.sql` (papoi@gmail.com, cajero@celeste.com,
bodeguero@celeste.com) siguen con sus contraseñas de Laravel. Cambia estas
claves desde la app (Admin → Usuarios) cuando quieras.

Si algún día quieres usar tu MariaDB del sistema en vez de la base de la app,
cambia `db_port` (y `db_pass`) en `api/config.local.php`.

## 2. ¿Hace falta la misma wifi?

- **Servidor local (tu PC):** sí, celular y PC en la misma red. En el login
  de la app toca *Servidor* y pon `http://IP-DEL-PC:8000` (la IP la ves con
  `ip -4 addr`; hoy era 192.168.1.111).
- **Servidor en internet (hosting):** no. Subes la carpeta `api/` a un
  hosting con PHP y la base, y en la app pones `https://tu-dominio.com/api`.

## 3. Correr la app

> ⚠️ Flutter falla si la ruta tiene `$` (tu carpeta es `/home/angel_abril$`).
> Copia el proyecto a una ruta sin `$` cada vez que cambie el código:
>
> ```bash
> rsync -a --exclude build --exclude .dart_tool ~/Proyectos/sistema-boutique-app/ /tmp/celeste/
> ```

```bash
cd /tmp/celeste && ~/flutter/bin/flutter run -d linux   # en el PC
cd /tmp/celeste && ~/flutter/bin/flutter run            # celular por USB (depuración USB activa)
cd /tmp/celeste && ~/flutter/bin/flutter build apk      # APK: build/app/outputs/flutter-apk/app-release.apk
```

Se entra con los mismos correos y claves del sistema Laravel (tabla `users`).
Roles con acceso: `admin`, `cajero`, `bodeguero` (los `cliente` no entran).

## 4. Qué hace la app

| Rol | Pantallas |
|---|---|
| Cajero | Inicio (ventas de hoy, stock crítico), **Vender** (buscar, carrito, cliente, registrar), **Ventas** (historial, recibo, devolución) |
| Bodeguero | Inicio, **Inventario** (buscar, stock crítico, entrada con proveedor, ajuste, crear/editar producto), **Movimientos** |
| Administrador | Todo lo anterior + **Admin**: reportes (hoy / 7 / 30 / 90 días), usuarios, categorías, proveedores, movimientos |

Cómo se guarda cada cosa en `bd-celeste` (elegido según los datos que ya hay):

- **Venta:** fila en `ventas` + `venta_items`, y descuenta `productos.stock`.
  Igual que Laravel, la venta no crea fila en `movimientos_stock`.
- **Devolución:** no hay tabla de devoluciones, así que la venta pasa a
  `estado = 'anulada'` y el stock vuelve con un movimiento `entrada`
  "Devolución venta #N".
- **Entrada:** `movimientos_stock` tipo `entrada`. Si eliges proveedor, va en
  el motivo ("— Proveedor: X") porque la tabla no tiene columna de proveedor.
- **Pérdida / merma:** tipo `salida`. **Corrección:** tipo `ajuste`.
  Siempre se guardan `stock_anterior` y `stock_nuevo`.
- **Producto nuevo con stock:** movimiento `entrada` "Stock inicial al crear
  producto", igual que Laravel.
- **Categorías:** son texto dentro de cada producto. Se crean escribiéndolas
  en el producto; desde Admin se pueden renombrar (cambia todos sus productos).
- **Usuarios:** se crean con bcrypt como Laravel. No se borran, solo se
  desactivan (`activo = 0`).
- **Fechas:** se guardan en UTC como Laravel y se muestran en hora de Colombia
  (`zona_horaria_bd` / `zona_horaria` en config.php).
- **Fotos:** en Inventario → tocar un producto → *Agregar / Cambiar foto*
  (cámara o galería). Se guardan en `api/storage/productos/` y en
  `productos.imagen` queda `productos/xxxx.jpg`, el mismo formato de Laravel.
  La API las sirve en `index.php?r=img&f=...`, y todos los celulares las ven
  en unos segundos (la app se actualiza sola cada 8 s). Para compartir la
  misma carpeta de fotos con la web, pon en `imagenes_dir` la ruta de
  `storage/app/public` de tu proyecto Laravel.

Pendiente: imprimir/compartir recibo; rediseño de la web (falta su código).

## 5. Rutas de la API

Todas usan `index.php?r=<ruta>` y el header `Authorization: Bearer <token>`
(menos `ping` y `auth/login`).

| Método | Ruta | Rol |
|---|---|---|
| POST | auth/login `{correo, password}` | — |
| GET | auth/me, resumen, categorias, proveedores | todos |
| GET | productos `?buscar=&disponibles=1`, productos/{id} | todos |
| POST / PUT | productos, productos/{id} `{nombre, categoria, precio, descripcion, stock, activo}` | bodeguero, admin |
| POST | productos/{id}/foto (multipart, campo `foto`, JPG/PNG/WEBP) | bodeguero, admin |
| GET | img `&f=productos/x.jpg` (público) | — |
| POST | ventas `{cliente_nombre, items:[{id_producto,cantidad}]}` | cajero, admin |
| GET | ventas `?desde=&hasta=&estado=`, ventas/{id} | cajero (solo las suyas), admin |
| POST | devoluciones `{id_venta, motivo}` | cajero, admin |
| POST | inventario/entrada `{id_producto,cantidad,id_proveedor,motivo}` | bodeguero, admin |
| POST | inventario/ajuste `{id_producto,cantidad,tipo,motivo}` (perdida, merma, ajuste_positivo, ajuste_negativo) | bodeguero, admin |
| GET | inventario/movimientos `?tipo=`, inventario/stock-bajo | bodeguero, admin |
| GET / POST / PUT | admin/usuarios, admin/usuarios/{id} (`{activo}` para activar/desactivar) | admin |
| GET | admin/categorias · POST admin/categorias/renombrar `{de, a}` | admin |
| GET / POST / PUT | admin/proveedores, admin/proveedores/{id} | admin |
| GET | admin/reportes `?desde=&hasta=` (AAAA-MM-DD) | admin |

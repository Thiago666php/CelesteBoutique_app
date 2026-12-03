<?php
/**
 * API JSON — Celeste Boutique (para la app Flutter)
 * Base de datos: bd-celeste (la misma del sistema Laravel).
 *
 * Rutas: index.php?r=<ruta>   (o /index.php/<ruta>, o /<ruta> con .htaccess)
 * Autenticación: header  Authorization: Bearer <token>  (se obtiene en auth/login)
 *
 * Reglas copiadas de lo que hace el sistema Laravel según sus datos:
 *  - Crear producto con stock registra un movimiento 'entrada' "Stock inicial al crear producto".
 *  - Una venta descuenta stock (sin registrar movimiento, igual que Laravel).
 *  - movimientos_stock guarda stock_anterior y stock_nuevo.
 */

declare(strict_types=1);

header('Content-Type: application/json; charset=utf-8');
header('Access-Control-Allow-Origin: *');
header('Access-Control-Allow-Headers: Content-Type, Authorization');
header('Access-Control-Allow-Methods: GET, POST, PUT, DELETE, OPTIONS');
if (($_SERVER['REQUEST_METHOD'] ?? 'GET') === 'OPTIONS') { http_response_code(204); exit; }

$config = require __DIR__ . '/config.php';
$TZ_LOCAL = new DateTimeZone($config['zona_horaria'] ?? 'America/Bogota');
$TZ_BD    = new DateTimeZone($config['zona_horaria_bd'] ?? 'UTC');
date_default_timezone_set($TZ_LOCAL->getName());

// ── Helpers ───────────────────────────────────────────────────
function responder(int $code, $data): never
{
    http_response_code($code);
    echo json_encode($data, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_PRESERVE_ZERO_FRACTION);
    exit;
}

function error(int $code, string $msg): never { responder($code, ['error' => $msg]); }

function cuerpo(): array
{
    $json = json_decode(file_get_contents('php://input') ?: '', true);
    return is_array($json) ? $json : $_POST;
}

function b64(string $s): string { return rtrim(strtr(base64_encode($s), '+/', '-_'), '='); }
function unb64(string $s): string { return base64_decode(strtr($s, '-_', '+/')) ?: ''; }

function crearToken(array $payload, string $secret): string
{
    $p = b64(json_encode($payload));
    return $p . '.' . b64(hash_hmac('sha256', $p, $secret, true));
}

function leerToken(string $token, string $secret): ?array
{
    $partes = explode('.', $token);
    if (count($partes) !== 2) return null;
    [$p, $firma] = $partes;
    if (!hash_equals(b64(hash_hmac('sha256', $p, $secret, true)), $firma)) return null;
    $data = json_decode(unb64($p), true);
    if (!is_array($data) || ($data['exp'] ?? 0) < time()) return null;
    return $data;
}

/** role de Laravel → rol de la app */
const ROLES = ['admin' => 'administrador', 'cajero' => 'cajero', 'bodeguero' => 'bodeguero'];
function rolApp(?string $role): ?string { return ROLES[$role] ?? null; }
function roleBD(string $rol): ?string { $k = array_search($rol, ROLES, true); return $k === false ? null : $k; }

/** Fecha/hora actual en la zona en que guarda Laravel. */
function ahora(): string { global $TZ_BD; return (new DateTime('now', $TZ_BD))->format('Y-m-d H:i:s'); }

/** Fecha de la BD → texto local dd/mm/aaaa hh:mm */
function fechaLocal(?string $f, string $formato = 'd/m/Y H:i'): ?string
{
    global $TZ_LOCAL, $TZ_BD;
    if (!$f) return null;
    return (new DateTime($f, $TZ_BD))->setTimezone($TZ_LOCAL)->format($formato);
}

/** Día local (AAAA-MM-DD) → límites en la zona de la BD */
function limiteBD(string $diaLocal, bool $fin): string
{
    global $TZ_LOCAL, $TZ_BD;
    $d = new DateTime($diaLocal . ($fin ? ' 23:59:59' : ' 00:00:00'), $TZ_LOCAL);
    return $d->setTimezone($TZ_BD)->format('Y-m-d H:i:s');
}

function hoyLocal(): string { global $TZ_LOCAL; return (new DateTime('now', $TZ_LOCAL))->format('Y-m-d'); }
function esFecha($v): bool { return is_string($v) && (bool) preg_match('/^\d{4}-\d{2}-\d{2}$/', $v); }

function num(array $rows, array $ints = [], array $floats = []): array
{
    foreach ($rows as &$r) {
        foreach ($ints as $k)   if (isset($r[$k])) $r[$k] = (int) $r[$k];
        foreach ($floats as $k) if (isset($r[$k])) $r[$k] = (float) $r[$k];
    }
    return $rows;
}

function q(string $sql, array $p = []): array
{
    global $db;
    $st = $db->prepare($sql);
    $st->execute($p);
    return $st->fetchAll(PDO::FETCH_ASSOC);
}

function q1(string $sql, array $p = []): ?array { return q($sql, $p)[0] ?? null; }

function ejecutar(string $sql, array $p = []): int
{
    global $db;
    $st = $db->prepare($sql);
    $st->execute($p);
    return $st->rowCount();
}

/** Ejecuta $fn en una transacción; devuelve su resultado o responde con el error. */
function transaccion(callable $fn)
{
    global $db;
    try {
        $db->beginTransaction();
        $r = $fn();
        $db->commit();
        return $r;
    } catch (Throwable $e) {
        if ($db->inTransaction()) $db->rollBack();
        error($e instanceof DomainException ? 400 : 500, $e->getMessage());
    }
}

function producto(array $p): array
{
    global $config;
    $base = (string) ($config['imagenes_url'] ?? '');
    if ($base === '') {
        // La API sirve la foto: index.php?r=img&f=productos/x.jpg
        $https = ($_SERVER['HTTPS'] ?? '') === 'on' || ($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '') === 'https';
        $base = getenv('PUBLIC_URL')
            ? rtrim((string) getenv('PUBLIC_URL'), '/') . '/index.php?r=img&f='
            : ($https ? 'https' : 'http') . '://' . ($_SERVER['HTTP_HOST'] ?? 'localhost') . ($_SERVER['SCRIPT_NAME'] ?? '/index.php') . '?r=img&f=';
    }
    $version = $p['updated_at'] ? '&v=' . strtotime((string) $p['updated_at']) : '';
    return [
        'id_producto' => (int) $p['id'],
        'nombre'      => $p['nombre'],
        'descripcion' => $p['descripcion'],
        'categoria'   => $p['categoria'] ?: 'Sin categoría',
        'precio'      => (float) $p['precio'],
        'stock'       => (int) $p['stock'],
        'activo'      => (int) $p['activo'],
        'imagen_url'  => $p['imagen']
            ? (str_contains($base, '?r=img') ? $base . rawurlencode(ltrim($p['imagen'], '/')) . $version
                                              : rtrim($base, '/') . '/' . ltrim($p['imagen'], '/'))
            : null,
    ];
}

/** Cambia el stock de un producto y registra el movimiento. $delta puede ser negativo. */
function moverStock(int $idProducto, int $delta, string $tipo, string $motivo, int $uid): void
{
    $p = q1("SELECT id, nombre, stock FROM productos WHERE id = :id FOR UPDATE", [':id' => $idProducto]);
    if (!$p) throw new DomainException('Producto no encontrado.');
    $antes = (int) $p['stock'];
    $despues = $antes + $delta;
    if ($despues < 0) throw new DomainException("Stock insuficiente para «{$p['nombre']}» (disponible: $antes).");
    $t = ahora();
    ejecutar("UPDATE productos SET stock = :s, updated_at = :t WHERE id = :id", [':s' => $despues, ':t' => $t, ':id' => $idProducto]);
    ejecutar(
        "INSERT INTO movimientos_stock (producto_id, user_id, tipo, cantidad, stock_anterior, stock_nuevo, motivo, created_at, updated_at)
         VALUES (:p, :u, :tipo, :c, :a, :n, :m, :t, :t2)",
        [':p' => $idProducto, ':u' => $uid, ':tipo' => $tipo, ':c' => abs($delta), ':a' => $antes, ':n' => $despues,
         ':m' => $motivo, ':t' => $t, ':t2' => $t]
    );
}

function venta(int $id): ?array
{
    $v = q1("SELECT v.*, u.name AS cajero FROM ventas v LEFT JOIN users u ON u.id = v.cajero_id WHERE v.id = :id", [':id' => $id]);
    if (!$v) return null;
    $det = q("SELECT i.*, p.nombre AS producto FROM venta_items i LEFT JOIN productos p ON p.id = i.producto_id WHERE i.venta_id = :id", [':id' => $id]);
    return [
        'id_venta'       => (int) $v['id'],
        'id_usuario'     => (int) $v['cajero_id'],
        'cliente_nombre' => $v['cliente'] ?: 'Cliente general',
        'total'          => (float) $v['total'],
        'estado'         => $v['estado'],
        'created_at'     => fechaLocal($v['created_at']),
        'cajero'         => $v['cajero'] ?? '—',
        'detalle'        => array_map(fn($d) => [
            'id_producto' => (int) $d['producto_id'],
            'producto'    => $d['producto'] ?? 'Producto eliminado',
            'cantidad'    => (int) $d['cantidad'],
            'precio_unit' => (float) $d['precio_unitario'],
            'subtotal'    => (float) $d['subtotal'],
        ], $det),
    ];
}

// ── Ruta ──────────────────────────────────────────────────────
$ruta   = trim((string) ($_GET['r'] ?? ($_SERVER['PATH_INFO'] ?? '')), '/');
$metodo = $_SERVER['REQUEST_METHOD'] ?? 'GET';
$seg    = $ruta === '' ? [] : explode('/', $ruta);
$id2    = (count($seg) >= 2 && ctype_digit($seg[count($seg) - 1])) ? (int) $seg[count($seg) - 1] : 0;
$base   = $id2 ? implode('/', array_slice($seg, 0, -1)) : $ruta; // p. ej. "ventas" para "ventas/7"

// Fotos de productos (públicas, como /storage en Laravel)
if ($ruta === 'img') {
    // Busca primero en la carpeta de fotos subidas y luego en las extra (solo lectura).
    $f = false;
    foreach (array_merge([$config['imagenes_dir']], $config['imagenes_extra'] ?? []) as $carpeta) {
        $dir = realpath((string) $carpeta);
        $c = $dir ? realpath($dir . '/' . ltrim((string) ($_GET['f'] ?? ''), '/')) : false;
        if ($dir && $c && str_starts_with($c, $dir . DIRECTORY_SEPARATOR) && is_file($c)) { $f = $c; break; }
    }
    if (!$f) { http_response_code(404); exit; }
    $tipos = ['jpg' => 'image/jpeg', 'jpeg' => 'image/jpeg', 'png' => 'image/png', 'webp' => 'image/webp', 'gif' => 'image/gif'];
    $mime = $tipos[strtolower(pathinfo($f, PATHINFO_EXTENSION))] ?? null;
    if (!$mime) { http_response_code(404); exit; }
    header('Content-Type: ' . $mime);
    header('Cache-Control: public, max-age=86400');
    header('Content-Length: ' . filesize($f));
    readfile($f);
    exit;
}

// ── Conexión ──────────────────────────────────────────────────
try {
    $db = new PDO(
        "mysql:host={$config['db_host']};port={$config['db_port']};dbname={$config['db_name']};charset=utf8mb4",
        $config['db_user'], $config['db_pass'],
        [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION, PDO::ATTR_TIMEOUT => 5]
            + (!empty($config['db_ssl']) && defined('PDO::MYSQL_ATTR_SSL_VERIFY_SERVER_CERT')
                ? [PDO::MYSQL_ATTR_SSL_CA => '', PDO::MYSQL_ATTR_SSL_VERIFY_SERVER_CERT => false] : [])
    );
    // Lee y escribe las fechas tal como las guarda Laravel (por defecto UTC),
    // sin que MySQL las convierta a la hora del servidor.
    $db->exec("SET time_zone = '" . (new DateTime('now', $TZ_BD))->format('P') . "'");
} catch (PDOException $e) {
    error(503, 'La base de datos está apagada o no responde. En el PC ejecuta ./iniciar.sh');
}

// Abrir la raíz en el navegador lleva a la versión web de la app.
if ($ruta === '' && !isset($_GET['r']) && is_file(__DIR__ . '/app/index.html')) {
    header('Location: app/');
    exit;
}

if ($ruta === '' || $ruta === 'ping') {
    responder(200, ['ok' => true, 'app' => 'Celeste Boutique API', 'base' => $config['db_name'], 'hora' => date('c')]);
}

if ($ruta === 'auth/login' && $metodo === 'POST') {
    $b = cuerpo();
    $correo = trim((string) ($b['correo'] ?? $b['email'] ?? ''));
    $pass   = (string) ($b['password'] ?? '');
    if ($correo === '' || $pass === '') error(422, 'Debe ingresar correo y contraseña');

    $u = q1("SELECT * FROM users WHERE email = :c LIMIT 1", [':c' => $correo]);
    if (!$u || !password_verify($pass, $u['password'])) error(401, 'Correo o contraseña incorrectos');
    if ((int) $u['activo'] !== 1) error(403, 'Tu usuario está inactivo. Habla con el administrador.');
    $rol = rolApp($u['role']);
    if (!$rol) error(403, 'Tu rol no tiene acceso a la app.');

    $token = crearToken(['uid' => (int) $u['id'], 'exp' => time() + 3600 * (int) $config['token_horas']], $config['secret']);
    responder(200, [
        'token'   => $token,
        'usuario' => ['id_usuario' => (int) $u['id'], 'nombre' => $u['name'], 'correo' => $u['email'], 'rol' => $rol],
    ]);
}

// ── Autenticación ─────────────────────────────────────────────
$auth = $_SERVER['HTTP_AUTHORIZATION'] ?? $_SERVER['REDIRECT_HTTP_AUTHORIZATION'] ?? '';
if (!$auth && function_exists('getallheaders')) {
    foreach (getallheaders() as $k => $v) if (strtolower($k) === 'authorization') $auth = $v;
}
$sesion = preg_match('/Bearer\s+(\S+)/', $auth, $m) ? leerToken($m[1], $config['secret']) : null;
if (!$sesion) error(401, 'Sesión no válida o vencida. Inicia sesión otra vez.');

// El usuario debe seguir activo y con rol válido (si lo cambian en la web, se aplica al instante).
$yo = q1("SELECT id, name, email, role FROM users WHERE id = :id AND activo = 1", [':id' => $sesion['uid']]);
if (!$yo || !rolApp($yo['role'])) error(401, 'Usuario inactivo o sin acceso');
$yo['rol'] = rolApp($yo['role']);
$uid = (int) $yo['id'];
$esAdmin = $yo['rol'] === 'administrador';
$minimo = (int) $config['stock_minimo'];

function permitir(array $roles): void
{
    global $yo;
    if (!in_array($yo['rol'], $roles, true)) error(403, 'No tienes permiso para esta acción');
}

switch (true) {

    case $ruta === 'auth/me':
        responder(200, ['usuario' => ['id_usuario' => $uid, 'nombre' => $yo['name'], 'correo' => $yo['email'], 'rol' => $yo['rol']]]);

    case $ruta === 'resumen':
        $p = [':d' => limiteBD(hoyLocal(), false), ':h' => limiteBD(hoyLocal(), true)];
        $sql = "SELECT COUNT(*) n, COALESCE(SUM(total),0) t FROM ventas WHERE estado='completada' AND created_at BETWEEN :d AND :h";
        if ($yo['rol'] === 'cajero') { $sql .= " AND cajero_id = :u"; $p[':u'] = $uid; }
        $hoy = q1($sql, $p);
        responder(200, [
            'ventas_hoy'    => (int) $hoy['n'],
            'total_hoy'     => (float) $hoy['t'],
            'stock_critico' => (int) q1("SELECT COUNT(*) n FROM productos WHERE activo=1 AND stock <= :m", [':m' => $minimo])['n'],
            'productos'     => (int) q1("SELECT COUNT(*) n FROM productos WHERE activo=1")['n'],
            'stock_minimo'  => $minimo,
        ]);

    // ── Catálogos ──
    case $ruta === 'categorias':
        // En bd-celeste la categoría es un texto dentro de cada producto.
        responder(200, num(q("SELECT categoria AS nombre, COUNT(*) productos FROM productos
                               WHERE categoria IS NOT NULL AND categoria <> '' GROUP BY categoria ORDER BY categoria"), ['productos']));

    case $ruta === 'proveedores':
        responder(200, num(q("SELECT id AS id_proveedor, nombre FROM proveedores WHERE activo=1 ORDER BY nombre"), ['id_proveedor']));

    // ── Productos ──
    case $ruta === 'productos' && $metodo === 'GET':
        $sql = "SELECT * FROM productos WHERE 1=1";
        $p = [];
        if (($_GET['disponibles'] ?? '') === '1' || $yo['rol'] === 'cajero') $sql .= " AND activo = 1 AND stock > 0";
        if (($b = trim((string) ($_GET['buscar'] ?? ''))) !== '') {
            $sql .= " AND (nombre LIKE :b OR categoria LIKE :b2)";
            $p = [':b' => "%$b%", ':b2' => "%$b%"];
        }
        responder(200, array_map('producto', q($sql . " ORDER BY nombre", $p)));

    case $base === 'productos' && $id2 && $metodo === 'GET':
        $p = q1("SELECT * FROM productos WHERE id = :id", [':id' => $id2]);
        $p ? responder(200, producto($p)) : error(404, 'Producto no encontrado');

    // Subir / cambiar la foto de un producto (multipart, campo "foto")
    case count($seg) === 3 && $seg[0] === 'productos' && ctype_digit($seg[1]) && $seg[2] === 'foto' && $metodo === 'POST':
        permitir(['bodeguero', 'administrador']);
        $idp = (int) $seg[1];
        $prod = q1("SELECT id, imagen FROM productos WHERE id = :id", [':id' => $idp]);
        if (!$prod) error(404, 'Producto no encontrado');
        $file = $_FILES['foto'] ?? null;
        if (!$file || ($file['error'] ?? 1) !== UPLOAD_ERR_OK) error(422, 'No llegó la foto (¿es muy pesada? máx. ' . (int) $config['foto_max_mb'] . ' MB).');
        if ($file['size'] > (int) $config['foto_max_mb'] * 1024 * 1024) error(422, 'La foto pesa más de ' . (int) $config['foto_max_mb'] . ' MB.');
        $info = @getimagesize($file['tmp_name']);
        $exts = [IMAGETYPE_JPEG => 'jpg', IMAGETYPE_PNG => 'png', IMAGETYPE_WEBP => 'webp'];
        if (!$info || !isset($exts[$info[2]])) error(422, 'Formato no válido. Usa JPG, PNG o WEBP.');
        $dir = rtrim((string) $config['imagenes_dir'], '/') . '/productos';
        if (!is_dir($dir) && !@mkdir($dir, 0775, true)) error(500, 'No se pudo crear la carpeta de fotos.');
        $nombre = 'productos/' . bin2hex(random_bytes(20)) . '.' . $exts[$info[2]];
        if (!move_uploaded_file($file['tmp_name'], rtrim((string) $config['imagenes_dir'], '/') . '/' . $nombre)) error(500, 'No se pudo guardar la foto.');
        ejecutar("UPDATE productos SET imagen = :i, updated_at = :t WHERE id = :id", [':i' => $nombre, ':t' => ahora(), ':id' => $idp]);
        // Borra la foto anterior solo si estaba en nuestra carpeta.
        if ($prod['imagen']) {
            $raiz = realpath((string) $config['imagenes_dir']);
            $vieja = $raiz ? realpath($raiz . '/' . ltrim($prod['imagen'], '/')) : false;
            if ($vieja && str_starts_with($vieja, $raiz . DIRECTORY_SEPARATOR)) @unlink($vieja);
        }
        responder(200, ['ok' => true, 'producto' => producto(q1("SELECT * FROM productos WHERE id = :id", [':id' => $idp]))]);

    case $ruta === 'productos' && $metodo === 'POST':
    case $base === 'productos' && $id2 && $metodo === 'PUT':
        permitir(['bodeguero', 'administrador']);
        $b = cuerpo();
        $nombre = trim((string) ($b['nombre'] ?? ''));
        $cat    = trim((string) ($b['categoria'] ?? ''));
        $precio = (float) ($b['precio'] ?? 0);
        if ($nombre === '') error(422, 'El nombre es obligatorio');
        if ($precio <= 0) error(422, 'El precio debe ser mayor a 0');
        $t = ahora();
        if ($id2) {
            $n = ejecutar("UPDATE productos SET nombre=:n, descripcion=:d, categoria=:c, precio=:p, activo=:a, updated_at=:t WHERE id=:id", [
                ':n' => $nombre, ':d' => trim((string) ($b['descripcion'] ?? '')) ?: null, ':c' => $cat ?: null,
                ':p' => $precio, ':a' => isset($b['activo']) ? ($b['activo'] ? 1 : 0) : 1, ':t' => $t, ':id' => $id2,
            ]);
            if (!$n && !q1("SELECT id FROM productos WHERE id=:id", [':id' => $id2])) error(404, 'Producto no encontrado');
            responder(200, ['ok' => true]);
        }
        $stock = max(0, (int) ($b['stock'] ?? 0));
        $nuevo = transaccion(function () use ($nombre, $b, $cat, $precio, $stock, $t, $uid, $db) {
            ejecutar("INSERT INTO productos (nombre, descripcion, categoria, precio, stock, activo, created_at, updated_at)
                      VALUES (:n, :d, :c, :p, 0, 1, :t, :t2)", [
                ':n' => $nombre, ':d' => trim((string) ($b['descripcion'] ?? '')) ?: null, ':c' => $cat ?: null,
                ':p' => $precio, ':t' => $t, ':t2' => $t,
            ]);
            $id = (int) $db->lastInsertId();
            if ($stock > 0) moverStock($id, $stock, 'entrada', 'Stock inicial al crear producto', $uid);
            return $id;
        });
        responder(201, ['ok' => true, 'id_producto' => $nuevo]);

    // ── Ventas ──
    case $ruta === 'ventas' && $metodo === 'POST':
        permitir(['cajero', 'administrador']);
        $b = cuerpo();
        $items = is_array($b['items'] ?? null) ? $b['items'] : [];
        if (!$items) error(422, 'Agrega al menos un producto a la venta.');
        $id = transaccion(function () use ($items, $b, $uid, $db) {
            // Agrupa por producto por si viene repetido.
            $cant = [];
            foreach ($items as $it) {
                $c = (int) ($it['cantidad'] ?? 0);
                if ($c <= 0) throw new DomainException('Cantidad inválida.');
                $cant[(int) ($it['id_producto'] ?? 0)] = ($cant[(int) ($it['id_producto'] ?? 0)] ?? 0) + $c;
            }
            $lineas = [];
            $total = 0.0;
            foreach ($cant as $idp => $c) {
                $p = q1("SELECT * FROM productos WHERE id = :id AND activo = 1 FOR UPDATE", [':id' => $idp]);
                if (!$p) throw new DomainException("Producto #$idp no encontrado o inactivo.");
                if ((int) $p['stock'] < $c) throw new DomainException("Stock insuficiente para «{$p['nombre']}» (disponible: {$p['stock']}).");
                $sub = round((float) $p['precio'] * $c, 2);
                $total += $sub;
                $lineas[] = [$p, $c, $sub];
            }
            $t = ahora();
            ejecutar("INSERT INTO ventas (cliente, total, estado, cajero_id, created_at, updated_at) VALUES (:c, :tot, 'completada', :u, :t, :t2)",
                [':c' => trim((string) ($b['cliente_nombre'] ?? '')) ?: null, ':tot' => $total, ':u' => $uid, ':t' => $t, ':t2' => $t]);
            $idv = (int) $db->lastInsertId();
            foreach ($lineas as [$p, $c, $sub]) {
                ejecutar("INSERT INTO venta_items (venta_id, producto_id, cantidad, precio_unitario, subtotal, created_at, updated_at)
                          VALUES (:v, :p, :c, :pu, :s, :t, :t2)",
                    [':v' => $idv, ':p' => $p['id'], ':c' => $c, ':pu' => $p['precio'], ':s' => $sub, ':t' => $t, ':t2' => $t]);
                ejecutar("UPDATE productos SET stock = stock - :c, updated_at = :t WHERE id = :id", [':c' => $c, ':t' => $t, ':id' => $p['id']]);
            }
            return $idv;
        });
        responder(201, ['ok' => true, 'id_venta' => $id]);

    case $ruta === 'ventas' && $metodo === 'GET':
        permitir(['cajero', 'administrador']);
        $sql = "SELECT v.*, u.name AS cajero FROM ventas v LEFT JOIN users u ON u.id = v.cajero_id WHERE 1=1";
        $p = [];
        if (!$esAdmin) { $sql .= " AND v.cajero_id = :u"; $p[':u'] = $uid; }
        if (esFecha($_GET['desde'] ?? null)) { $sql .= " AND v.created_at >= :d"; $p[':d'] = limiteBD($_GET['desde'], false); }
        if (esFecha($_GET['hasta'] ?? null)) { $sql .= " AND v.created_at <= :h"; $p[':h'] = limiteBD($_GET['hasta'], true); }
        if (in_array($_GET['estado'] ?? '', ['completada', 'anulada'], true)) { $sql .= " AND v.estado = :e"; $p[':e'] = $_GET['estado']; }
        responder(200, array_map(fn($v) => [
            'id_venta' => (int) $v['id'], 'cliente_nombre' => $v['cliente'] ?: 'Cliente general', 'total' => (float) $v['total'],
            'estado' => $v['estado'], 'fecha' => fechaLocal($v['created_at']), 'cajero' => $v['cajero'] ?? '—',
        ], q($sql . " ORDER BY v.created_at DESC, v.id DESC LIMIT 200", $p)));

    case $base === 'ventas' && $id2:
        permitir(['cajero', 'administrador']);
        $v = venta($id2);
        if (!$v) error(404, "Venta #$id2 no encontrada.");
        responder(200, $v);

    // ── Devolución: anula la venta y devuelve el stock (bd-celeste no tiene tabla de devoluciones) ──
    case $ruta === 'devoluciones' && $metodo === 'POST':
        permitir(['cajero', 'administrador']);
        $b = cuerpo();
        $idv = (int) ($b['id_venta'] ?? 0);
        if (!$idv) error(422, 'Número de venta requerido.');
        $motivo = trim((string) ($b['motivo'] ?? ''));
        transaccion(function () use ($idv, $motivo, $uid) {
            $v = q1("SELECT * FROM ventas WHERE id = :id FOR UPDATE", [':id' => $idv]);
            if (!$v) throw new DomainException("Venta #$idv no encontrada.");
            if ($v['estado'] === 'anulada') throw new DomainException('Esta venta ya fue anulada.');
            foreach (q("SELECT producto_id, cantidad FROM venta_items WHERE venta_id = :id", [':id' => $idv]) as $it) {
                moverStock((int) $it['producto_id'], (int) $it['cantidad'], 'entrada',
                    "Devolución venta #$idv" . ($motivo !== '' ? ": $motivo" : ''), $uid);
            }
            ejecutar("UPDATE ventas SET estado = 'anulada', updated_at = :t WHERE id = :id", [':t' => ahora(), ':id' => $idv]);
        });
        responder(201, ['ok' => true]);

    // ── Inventario ──
    case $ruta === 'inventario/entrada' && $metodo === 'POST':
        permitir(['bodeguero', 'administrador']);
        $b = cuerpo();
        $cant = (int) ($b['cantidad'] ?? 0);
        if ((int) ($b['id_producto'] ?? 0) <= 0 || $cant <= 0) error(422, 'Producto y cantidad (mayor a 0) son obligatorios');
        $motivo = trim((string) ($b['motivo'] ?? '')) ?: 'Entrada de mercancía';
        if (!empty($b['id_proveedor'])) {
            $pv = q1("SELECT nombre FROM proveedores WHERE id = :id", [':id' => (int) $b['id_proveedor']]);
            if ($pv) $motivo .= " — Proveedor: {$pv['nombre']}";
        }
        transaccion(fn() => moverStock((int) $b['id_producto'], $cant, 'entrada', $motivo, $uid));
        responder(201, ['ok' => true]);

    case $ruta === 'inventario/ajuste' && $metodo === 'POST':
        permitir(['bodeguero', 'administrador']);
        $b = cuerpo();
        $tipos = [ // tipo app => [tipo en BD, signo, prefijo del motivo]
            'perdida'         => ['salida', -1, 'Pérdida'],
            'merma'           => ['salida', -1, 'Merma'],
            'ajuste_negativo' => ['ajuste', -1, 'Ajuste'],
            'ajuste_positivo' => ['ajuste', 1, 'Ajuste'],
        ];
        $t = $tipos[$b['tipo'] ?? ''] ?? error(422, 'Tipo de ajuste no válido');
        $cant = (int) ($b['cantidad'] ?? 0);
        if ((int) ($b['id_producto'] ?? 0) <= 0 || $cant <= 0) error(422, 'Producto y cantidad (mayor a 0) son obligatorios');
        $motivo = trim((string) ($b['motivo'] ?? ''));
        transaccion(fn() => moverStock((int) $b['id_producto'], $t[1] * $cant, $t[0], $t[2] . ($motivo !== '' ? ": $motivo" : ''), $uid));
        responder(201, ['ok' => true]);

    case $ruta === 'inventario/movimientos':
        permitir(['bodeguero', 'administrador']);
        $sql = "SELECT m.*, p.nombre AS producto, u.name AS usuario FROM movimientos_stock m
                LEFT JOIN productos p ON p.id = m.producto_id LEFT JOIN users u ON u.id = m.user_id WHERE 1=1";
        $p = [];
        if (in_array($_GET['tipo'] ?? '', ['entrada', 'ajuste', 'salida'], true)) { $sql .= " AND m.tipo = :t"; $p[':t'] = $_GET['tipo']; }
        if ((int) ($_GET['id_producto'] ?? 0)) { $sql .= " AND m.producto_id = :p"; $p[':p'] = (int) $_GET['id_producto']; }
        responder(200, array_map(fn($m) => [
            'id_movimiento'  => (int) $m['id'],
            'tipo'           => $m['tipo'],
            'cambio'         => (int) $m['stock_nuevo'] - (int) $m['stock_anterior'],
            'cantidad'       => (int) $m['cantidad'],
            'stock_anterior' => (int) $m['stock_anterior'],
            'stock_nuevo'    => (int) $m['stock_nuevo'],
            'motivo'         => $m['motivo'],
            'fecha'          => fechaLocal($m['created_at']),
            'producto'       => $m['producto'] ?? 'Producto eliminado',
            'usuario'        => $m['usuario'] ?? '—',
        ], q($sql . " ORDER BY m.created_at DESC, m.id DESC LIMIT 300", $p)));

    case $ruta === 'inventario/stock-bajo':
        responder(200, array_map('producto', q("SELECT * FROM productos WHERE activo=1 AND stock <= :m ORDER BY stock",
            [':m' => (int) ($_GET['umbral'] ?? $minimo)])));

    // ══ Administrador ═════════════════════════════════════════

    case $ruta === 'admin/usuarios' && $metodo === 'GET':
        permitir(['administrador']);
        responder(200, array_map(fn($u) => [
            'id_usuario' => (int) $u['id'], 'nombre' => $u['name'], 'correo' => $u['email'],
            'rol' => rolApp($u['role']) ?? $u['role'], 'activo' => (int) $u['activo'], 'created_at' => fechaLocal($u['created_at']),
        ], q("SELECT * FROM users ORDER BY created_at DESC, id DESC")));

    case $ruta === 'admin/usuarios' && $metodo === 'POST':
        permitir(['administrador']);
        $b = cuerpo();
        $nombre = trim((string) ($b['nombre'] ?? ''));
        $correo = trim((string) ($b['correo'] ?? ''));
        $pass   = (string) ($b['password'] ?? '');
        $role   = roleBD((string) ($b['rol'] ?? ''));
        if ($nombre === '' || !filter_var($correo, FILTER_VALIDATE_EMAIL)) error(422, 'Nombre y correo válido son obligatorios');
        if (strlen($pass) < 8) error(422, 'La contraseña debe tener al menos 8 caracteres');
        if (!$role) error(422, 'Rol no válido');
        if (q1("SELECT id FROM users WHERE email = :e", [':e' => $correo])) error(409, 'Este correo ya está registrado');
        $t = ahora();
        ejecutar("INSERT INTO users (name, email, role, activo, password, created_at, updated_at) VALUES (:n, :e, :r, 1, :p, :t, :t2)", [
            ':n' => $nombre, ':e' => $correo, ':r' => $role, ':p' => password_hash($pass, PASSWORD_BCRYPT, ['cost' => 12]), ':t' => $t, ':t2' => $t,
        ]);
        responder(201, ['ok' => true]);

    case $base === 'admin/usuarios' && $id2 && $metodo === 'PUT':
        permitir(['administrador']);
        $b = cuerpo();
        if (!q1("SELECT id FROM users WHERE id = :id", [':id' => $id2])) error(404, 'Usuario no encontrado');
        $t = ahora();
        if (array_key_exists('activo', $b)) {
            if ($id2 === $uid) error(422, 'No puedes desactivar tu propio usuario');
            ejecutar("UPDATE users SET activo = :a, updated_at = :t WHERE id = :id", [':a' => $b['activo'] ? 1 : 0, ':t' => $t, ':id' => $id2]);
            responder(200, ['ok' => true]);
        }
        $nombre = trim((string) ($b['nombre'] ?? ''));
        $role = roleBD((string) ($b['rol'] ?? ''));
        if ($nombre === '' || !$role) error(422, 'Nombre y rol son obligatorios');
        if ($id2 === $uid && $role !== 'admin') error(422, 'No puedes quitarte a ti mismo el rol de administrador');
        $sql = "UPDATE users SET name = :n, role = :r, updated_at = :t";
        $p = [':n' => $nombre, ':r' => $role, ':t' => $t, ':id' => $id2];
        if (!empty($b['password'])) {
            if (strlen((string) $b['password']) < 8) error(422, 'La contraseña debe tener al menos 8 caracteres');
            $sql .= ", password = :p";
            $p[':p'] = password_hash((string) $b['password'], PASSWORD_BCRYPT, ['cost' => 12]);
        }
        ejecutar("$sql WHERE id = :id", $p);
        responder(200, ['ok' => true]);

    // Categorías: renombrar (cambia el texto en todos los productos de esa categoría)
    case $ruta === 'admin/categorias' && $metodo === 'GET':
        permitir(['administrador']);
        responder(200, num(q("SELECT COALESCE(NULLIF(categoria,''),'Sin categoría') AS nombre, COUNT(*) productos,
                                     SUM(activo=1) activos, SUM(stock) unidades
                              FROM productos GROUP BY COALESCE(NULLIF(categoria,''),'Sin categoría') ORDER BY nombre"),
            ['productos', 'activos', 'unidades']));

    case $ruta === 'admin/categorias/renombrar' && $metodo === 'POST':
        permitir(['administrador']);
        $b = cuerpo();
        $de = trim((string) ($b['de'] ?? ''));
        $a  = trim((string) ($b['a'] ?? ''));
        if ($de === '' || $a === '') error(422, 'Indica el nombre actual y el nuevo');
        $n = ejecutar("UPDATE productos SET categoria = :a, updated_at = :t WHERE categoria = :de", [':a' => $a, ':t' => ahora(), ':de' => $de]);
        responder(200, ['ok' => true, 'productos' => $n]);

    // Proveedores
    case $ruta === 'admin/proveedores' && $metodo === 'GET':
        permitir(['administrador']);
        responder(200, array_map(fn($p) => [
            'id_proveedor' => (int) $p['id'], 'nombre' => $p['nombre'], 'ruc' => $p['ruc'], 'telefono' => $p['telefono'],
            'correo' => $p['correo'], 'activo' => (int) $p['activo'],
        ], q("SELECT * FROM proveedores ORDER BY nombre")));

    case $ruta === 'admin/proveedores' && $metodo === 'POST':
    case $base === 'admin/proveedores' && $id2 && $metodo === 'PUT':
        permitir(['administrador']);
        $b = cuerpo();
        $t = ahora();
        if ($id2 && array_key_exists('activo', $b) && count($b) === 1) {
            ejecutar("UPDATE proveedores SET activo = :a, updated_at = :t WHERE id = :id", [':a' => $b['activo'] ? 1 : 0, ':t' => $t, ':id' => $id2]);
            responder(200, ['ok' => true]);
        }
        $d = [];
        foreach (['nombre', 'ruc', 'telefono', 'correo'] as $k) {
            $v = trim((string) ($b[$k] ?? ''));
            $d[$k] = $v === '' ? null : $v;
        }
        if (!$d['nombre']) error(422, 'El nombre es obligatorio');
        if ($d['correo'] && !filter_var($d['correo'], FILTER_VALIDATE_EMAIL)) error(422, 'Correo no válido');
        if ($d['ruc'] && q1("SELECT id FROM proveedores WHERE ruc = :r AND id <> :id", [':r' => $d['ruc'], ':id' => $id2]))
            error(409, 'Ya existe un proveedor con ese NIT/RUC');
        $p = [':n' => $d['nombre'], ':r' => $d['ruc'], ':tel' => $d['telefono'], ':c' => $d['correo'], ':t' => $t];
        if ($id2) {
            ejecutar("UPDATE proveedores SET nombre=:n, ruc=:r, telefono=:tel, correo=:c, updated_at=:t WHERE id=:id", $p + [':id' => $id2]);
        } else {
            ejecutar("INSERT INTO proveedores (nombre, ruc, telefono, correo, activo, created_at, updated_at) VALUES (:n, :r, :tel, :c, 1, :t, :t2)", $p + [':t2' => $t]);
        }
        responder($id2 ? 200 : 201, ['ok' => true]);

    // Reportes
    case $ruta === 'admin/reportes':
        permitir(['administrador']);
        $desde = esFecha($_GET['desde'] ?? null) ? $_GET['desde'] : (new DateTime('-29 days', $TZ_LOCAL))->format('Y-m-d');
        $hasta = esFecha($_GET['hasta'] ?? null) ? $_GET['hasta'] : hoyLocal();
        $p = [':d' => limiteBD($desde, false), ':h' => limiteBD($hasta, true)];

        $ventas = q("SELECT v.id, v.total, v.estado, v.created_at, COALESCE(u.name,'—') cajero
                     FROM ventas v LEFT JOIN users u ON u.id = v.cajero_id WHERE v.created_at BETWEEN :d AND :h", $p);
        $items = q("SELECT i.cantidad, i.subtotal, COALESCE(pr.nombre,'Producto eliminado') nombre,
                           COALESCE(NULLIF(pr.categoria,''),'Sin categoría') categoria
                    FROM venta_items i JOIN ventas v ON v.id = i.venta_id LEFT JOIN productos pr ON pr.id = i.producto_id
                    WHERE v.estado = 'completada' AND v.created_at BETWEEN :d AND :h", $p);

        $ok = array_filter($ventas, fn($v) => $v['estado'] === 'completada');
        $anul = array_filter($ventas, fn($v) => $v['estado'] === 'anulada');
        $ingresos = array_sum(array_column($ok, 'total'));

        $agrupar = function (array $rows, callable $clave, string $campoCant, string $campoTotal) {
            $g = [];
            foreach ($rows as $r) {
                $k = $clave($r);
                $g[$k] ??= ['nombre' => $k, $campoCant => 0, 'total' => 0.0];
                $g[$k][$campoCant] += $campoCant === 'ventas' ? 1 : (int) $r['cantidad'];
                $g[$k]['total'] += (float) $r[$campoTotal];
            }
            return array_values($g);
        };

        $porDia = $agrupar($ok, fn($v) => fechaLocal($v['created_at'], 'Y-m-d'), 'ventas', 'total');
        usort($porDia, fn($a, $b) => strcmp($a['nombre'], $b['nombre']));
        $porDia = array_map(fn($d) => ['dia' => $d['nombre'], 'ventas' => $d['ventas'], 'total' => $d['total']], $porDia);

        $top = $agrupar($items, fn($i) => $i['nombre'], 'unidades', 'subtotal');
        usort($top, fn($a, $b) => $b['unidades'] <=> $a['unidades']);
        $cats = $agrupar($items, fn($i) => $i['categoria'], 'unidades', 'subtotal');
        usort($cats, fn($a, $b) => $b['total'] <=> $a['total']);
        $caj = $agrupar($ok, fn($v) => $v['cajero'], 'ventas', 'total');
        usort($caj, fn($a, $b) => $b['total'] <=> $a['total']);

        responder(200, [
            'desde' => $desde, 'hasta' => $hasta,
            'kpis' => [
                'ventas'           => count($ok),
                'ingresos'         => (float) $ingresos,
                'ticket_promedio'  => count($ok) ? round($ingresos / count($ok)) : 0,
                'devoluciones'     => count($anul),
                'monto_devuelto'   => (float) array_sum(array_column($anul, 'total')),
                'valor_inventario' => (float) q1("SELECT COALESCE(SUM(precio*stock),0) v FROM productos WHERE activo=1")['v'],
                'productos'        => (int) q1("SELECT COUNT(*) n FROM productos WHERE activo=1")['n'],
                'stock_critico'    => (int) q1("SELECT COUNT(*) n FROM productos WHERE activo=1 AND stock <= :m", [':m' => $minimo])['n'],
                'usuarios'         => (int) q1("SELECT COUNT(*) n FROM users WHERE activo=1")['n'],
                'proveedores'      => (int) q1("SELECT COUNT(*) n FROM proveedores WHERE activo=1")['n'],
            ],
            'ventas_por_dia' => $porDia,
            'top_productos'  => array_slice($top, 0, 10),
            'por_categoria'  => $cats,
            'por_cajero'     => $caj,
        ]);

    default:
        error(404, "Ruta no encontrada: $metodo $ruta");
}

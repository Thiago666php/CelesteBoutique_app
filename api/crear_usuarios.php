<?php
/**
 * Crea (o actualiza la clave de) un usuario de acceso por rol en bd-celeste.
 * Uso: php crear_usuarios.php [host] [puerto]
 * No modifica los usuarios que ya existían en la base.
 */
if (PHP_SAPI !== 'cli') { http_response_code(404); exit; }

$host   = $argv[1] ?? '127.0.0.1';
$puerto = $argv[2] ?? '3307';

$usuarios = [
    ['Administrador App', 'admin@celeste.app',  'admin',     getenv('CLAVE_ADMIN') ?: null],
    ['Cajero App',        'cajero@celeste.app', 'cajero',    getenv('CLAVE_CAJERO') ?: null],
    ['Bodeguero App',     'bodega@celeste.app', 'bodeguero', getenv('CLAVE_BODEGA') ?: null],
];

$db = new PDO("mysql:host=$host;port=$puerto;dbname=bd-celeste;charset=utf8mb4", 'root', '',
    [PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION]);
$db->exec("SET time_zone = '+00:00'");
$ahora = gmdate('Y-m-d H:i:s');

$st = $db->prepare(
    "INSERT INTO users (name, email, role, activo, email_verified_at, password, created_at, updated_at)
     VALUES (:n, :e, :r, 1, :t, :p, :t2, :t3)
     ON DUPLICATE KEY UPDATE role = VALUES(role), activo = 1, password = VALUES(password), updated_at = VALUES(updated_at)"
);
// Las claves no se guardan en el código: se toman de las variables de entorno
// (CLAVE_ADMIN, CLAVE_CAJERO, CLAVE_BODEGA) o se generan al azar y se muestran una vez.
foreach ($usuarios as [$nombre, $correo, $rol, $clave]) {
    $clave ??= 'Celeste-' . bin2hex(random_bytes(4));
    $st->execute([':n' => $nombre, ':e' => $correo, ':r' => $rol, ':t' => $ahora,
                  ':p' => password_hash($clave, PASSWORD_BCRYPT, ['cost' => 12]), ':t2' => $ahora, ':t3' => $ahora]);
    echo "  $rol: $correo  /  clave: $clave\n";
}

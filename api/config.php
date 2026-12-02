<?php
/**
 * Configuración de la API móvil — Celeste Boutique
 *
 * Base de datos: bd-celeste (la del sistema Laravel).
 * Para cambiar algo sin tocar este archivo, crea config.local.php
 * (ver config.local.example.php).
 */
$config = [
    'db_host'  => '127.0.0.1',
    'db_port'  => '3306',
    'db_name'  => 'bd-celeste',
    'db_user'  => 'root',
    'db_pass'  => '',

    // Clave para firmar los tokens de sesión de la app. CÁMBIALA en producción.
    'secret'   => 'cambia-esta-clave-celeste-boutique',

    // Horas que dura una sesión en la app antes de pedir login otra vez.
    'token_horas' => 12,

    // Zona horaria para mostrar fechas y calcular "hoy".
    'zona_horaria' => 'America/Bogota',

    // Zona horaria en la que Laravel GUARDA las fechas (created_at).
    // Laravel usa UTC por defecto (APP_TIMEZONE / config/app.php 'timezone').
    // Si tu Laravel tiene 'America/Bogota', cámbialo aquí también.
    'zona_horaria_bd' => 'UTC',

    // Umbral por defecto para "stock crítico".
    'stock_minimo' => 5,

    // Carpeta donde están las fotos de productos. La columna productos.imagen
    // guarda rutas como 'productos/abc.jpg' (igual que Laravel), relativas a
    // esta carpeta. Si tienes el proyecto Laravel en este PC, apunta a su
    // storage/app/public para compartir las mismas fotos con la web.
    'imagenes_dir' => __DIR__ . '/storage',

    // Opcional: URL pública alternativa de las fotos (p. ej. la de Laravel:
    // 'http://IP:8001/storage/'). Vacío = la API sirve las fotos ella misma.
    'imagenes_url' => '',

    // Tamaño máximo de una foto subida desde la app (MB).
    'foto_max_mb' => 6,
];

if (file_exists(__DIR__ . '/config.local.php')) {
    $config = array_merge($config, require __DIR__ . '/config.local.php');
}

return $config;

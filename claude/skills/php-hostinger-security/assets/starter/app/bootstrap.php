<?php
declare(strict_types=1);

// Loaded by public_html/index.php and by the scripts in tools/. Prints nothing by itself.

define('BASE_PATH', dirname(__DIR__));

ini_set('display_errors', '0');
ini_set('log_errors', '1');
ini_set('error_log', BASE_PATH . '/storage/logs/php-error.log');
header_remove('X-Powered-By');

spl_autoload_register(static function (string $class): void {
    if (str_starts_with($class, 'App\\')) {
        $file = __DIR__ . '/' . str_replace('\\', '/', substr($class, 4)) . '.php';
        if (is_file($file)) {
            require $file;
        }
    }
});

require __DIR__ . '/helpers.php';

// Details go to the log; the visitor sees a generic message (no paths, versions or SQL).
set_exception_handler(static function (Throwable $e): void {
    error_log((string) $e);
    if (PHP_SAPI === 'cli') {
        fwrite(STDERR, 'Error: ' . $e->getMessage() . PHP_EOL);
        exit(1);
    }
    if (!headers_sent()) {
        http_response_code(500);
        header('Content-Type: text/html; charset=utf-8');
        header('Cache-Control: no-store');
    }
    echo '<!doctype html><meta charset="utf-8"><title>Erro</title><p>Algo deu errado. Tente de novo em alguns minutos.</p>';
});

// The repository folder (local) first, then the folder above it (Hostinger: outside the web root).
App\Core\Env::load([BASE_PATH . '/.env', dirname(BASE_PATH) . '/.env']);

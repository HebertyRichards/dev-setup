<?php
declare(strict_types=1);

// Local server (php -S localhost:8000 -t public_html public_html/index.php): real files such as CSS
// and images are served as they are; every other URL goes to the router.
if (PHP_SAPI === 'cli-server') {
    $path = parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH);
    $file = is_string($path) ? realpath(__DIR__ . rawurldecode($path)) : false;
    if ($file !== false && is_file($file) && str_starts_with($file, __DIR__ . DIRECTORY_SEPARATOR) && $file !== __FILE__) {
        return false;
    }
}

require dirname(__DIR__) . '/app/bootstrap.php';
App\Core\App::run();

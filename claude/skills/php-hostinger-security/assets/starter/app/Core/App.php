<?php
declare(strict_types=1);

namespace App\Core;

final class App
{
    public static function run(): void
    {
        $config = require BASE_PATH . '/app/routes.php';
        $response = (new Router($config['routes'], $config['middleware']))->dispatch(Request::fromGlobals());
        if (self::isDemo()) {
            $response = $response->withHeader('X-Robots-Tag', 'noindex, nofollow');
        }
        $response->send();
    }

    /** Demo until APP_DEMO=0 is set on purpose: a forgotten flag keeps the site out of Google. */
    public static function isDemo(): bool
    {
        return Env::get('APP_DEMO', '1') !== '0';
    }
}

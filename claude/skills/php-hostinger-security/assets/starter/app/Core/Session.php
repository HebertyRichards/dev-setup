<?php
declare(strict_types=1);

namespace App\Core;

/** Started only by pages that need it (login, forms), so public pages stay cacheable. */
final class Session
{
    public static function start(): void
    {
        if (session_status() === PHP_SESSION_ACTIVE) {
            return;
        }
        ini_set('session.use_strict_mode', '1');
        ini_set('session.use_only_cookies', '1');
        session_name('sid');
        session_set_cookie_params(self::cookie());
        session_start();
        // A page with a session (CSRF token, logged-in data) must never be stored by a cache or CDN.
        header('Cache-Control: private, no-store');
    }

    public static function regenerate(): void
    {
        self::start();
        session_regenerate_id(true);
    }

    public static function destroy(): void
    {
        self::start();
        $_SESSION = [];
        session_destroy();
        setcookie(session_name(), '', ['expires' => time() - 3600] + self::cookie());
    }

    /** @return array{path: string, secure: bool, httponly: bool, samesite: string} */
    private static function cookie(): array
    {
        return [
            'path' => '/',
            'secure' => str_starts_with(Env::get('APP_URL'), 'https://'),
            'httponly' => true,
            'samesite' => 'Lax',
        ];
    }
}

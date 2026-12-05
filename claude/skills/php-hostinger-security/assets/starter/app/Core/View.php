<?php
declare(strict_types=1);

namespace App\Core;

final class View
{
    /** Renders app/Views/<template>.php inside app/Views/layout.php. Templates escape with e(). */
    public static function render(string $template, array $data = []): string
    {
        if (!preg_match('#^[a-z0-9_-]+(/[a-z0-9_-]+)*$#', $template)) {
            throw new \InvalidArgumentException('Invalid template name');
        }
        $content = self::capture(BASE_PATH . "/app/Views/$template.php", $data);
        return self::capture(BASE_PATH . '/app/Views/layout.php', ['content' => $content] + $data);
    }

    private static function capture(string $__file, array $__data): string
    {
        extract($__data, EXTR_SKIP);
        ob_start();
        require $__file;
        return (string) ob_get_clean();
    }
}

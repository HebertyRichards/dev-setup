<?php
declare(strict_types=1);

namespace App\Services;

use App\Core\Database;

/**
 * Counts hits per key in MySQL (shared hosting has no Redis). Keys are stored as SHA-256,
 * so the table holds no e-mail or IP in clear text.
 */
final class RateLimiter
{
    public function tooMany(string $key, int $max, int $seconds): bool
    {
        $st = Database::pdo()->prepare(
            'SELECT COUNT(*) FROM rate_limits WHERE limit_key = ? AND created_at > NOW() - INTERVAL ? SECOND'
        );
        $st->execute([hash('sha256', $key), $seconds]);
        return (int) $st->fetchColumn() >= $max;
    }

    public function hit(string $key): void
    {
        $pdo = Database::pdo();
        $pdo->prepare('INSERT INTO rate_limits (limit_key) VALUES (?)')->execute([hash('sha256', $key)]);
        if (random_int(1, 100) === 1) {
            $pdo->exec('DELETE FROM rate_limits WHERE created_at < NOW() - INTERVAL 1 DAY');
        }
    }

    public function clear(string $key): void
    {
        Database::pdo()->prepare('DELETE FROM rate_limits WHERE limit_key = ?')->execute([hash('sha256', $key)]);
    }
}

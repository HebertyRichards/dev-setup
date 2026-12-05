<?php
declare(strict_types=1);

namespace App\Core;

/**
 * Reads .env as KEY=value lines. The value is everything after the first "=" (so passwords may
 * contain ; # = and quotes, which parse_ini_file would cut). Lines starting with # are comments.
 */
final class Env
{
    /** @var array<string, string> */
    private static array $values = [];

    /** @param list<string> $candidates the first file that exists wins */
    public static function load(array $candidates): void
    {
        foreach ($candidates as $file) {
            if (!is_file($file)) {
                continue;
            }
            $lines = file($file, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES);
            if ($lines === false) {
                throw new \RuntimeException('Could not read the .env file');
            }
            foreach ($lines as $line) {
                $line = trim($line);
                if ($line === '' || $line[0] === '#' || !str_contains($line, '=')) {
                    continue;
                }
                [$key, $value] = explode('=', $line, 2);
                $value = trim($value);
                if (strlen($value) >= 2 && $value[0] === $value[-1] && ($value[0] === '"' || $value[0] === "'")) {
                    $value = substr($value, 1, -1);
                }
                self::$values[trim($key)] = $value;
            }
            return;
        }
        throw new \RuntimeException('.env not found (expected in the project folder or the folder above it)');
    }

    /** A key without a default must exist and be non-empty: a missing secret stops the app (fail closed). */
    public static function get(string $key, ?string $default = null): string
    {
        $value = self::$values[$key] ?? '';
        if ($value !== '') {
            return $value;
        }
        if ($default === null) {
            throw new \RuntimeException("Missing $key in .env");
        }
        return $default;
    }
}

<?php
declare(strict_types=1);

namespace App\Core;

final class Request
{
    /** @var array<string, string> route parameters, e.g. {id} */
    public array $params = [];

    /**
     * @param array<string, mixed> $query
     * @param array<string, mixed> $body
     */
    public function __construct(
        public readonly string $method,
        public readonly string $path,
        private readonly array $query,
        private readonly array $body,
        public readonly string $ip,
    ) {
    }

    public static function fromGlobals(): self
    {
        $path = parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH);
        $path = '/' . trim(rawurldecode(is_string($path) ? $path : '/'), '/');
        // Behind Cloudflare REMOTE_ADDR is Cloudflare's address; see the login throttling recipe.
        return new self(
            strtoupper($_SERVER['REQUEST_METHOD'] ?? 'GET'),
            $path,
            $_GET,
            $_POST,
            (string) ($_SERVER['REMOTE_ADDR'] ?? '')
        );
    }

    /** Form fields as strings only; a Schema decides which ones are allowed. */
    public function all(): array
    {
        return array_filter($this->body, 'is_string');
    }

    public function input(string $key): ?string
    {
        $value = $this->body[$key] ?? null;
        return is_string($value) ? $value : null;
    }

    public function query(string $key): ?string
    {
        $value = $this->query[$key] ?? null;
        return is_string($value) ? $value : null;
    }
}

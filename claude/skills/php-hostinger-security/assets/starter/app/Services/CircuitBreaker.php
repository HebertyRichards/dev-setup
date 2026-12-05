<?php
declare(strict_types=1);

namespace App\Services;

/**
 * After $threshold failures in a row, calls to the service are skipped for $cooldown seconds and
 * the caller shows its fallback at once. PHP keeps nothing between requests, so the state is a
 * small file in storage/ (outside the web root).
 */
final class CircuitBreaker
{
    private string $file;

    public function __construct(string $service, private int $threshold = 5, private int $cooldown = 60)
    {
        if (!preg_match('/^[a-z0-9-]{1,40}$/', $service)) {
            throw new \InvalidArgumentException('Service name: lowercase letters, digits and "-" only');
        }
        $this->file = BASE_PATH . "/storage/cache/circuit-$service.json";
    }

    public function isOpen(): bool
    {
        $state = $this->state();
        return $state['failures'] >= $this->threshold && time() - $state['last'] < $this->cooldown;
    }

    public function record(bool $ok): void
    {
        $state = $this->state();
        $state = $ok ? ['failures' => 0, 'last' => 0] : ['failures' => $state['failures'] + 1, 'last' => time()];
        file_put_contents($this->file, json_encode($state), LOCK_EX);
    }

    /** @return array{failures: int, last: int} */
    private function state(): array
    {
        $raw = is_file($this->file) ? json_decode((string) file_get_contents($this->file), true) : null;
        return [
            'failures' => (int) ($raw['failures'] ?? 0),
            'last' => (int) ($raw['last'] ?? 0),
        ];
    }
}

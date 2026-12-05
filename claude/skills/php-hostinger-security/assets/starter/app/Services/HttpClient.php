<?php
declare(strict_types=1);

namespace App\Services;

/**
 * Every call to an outside API goes through here: HTTPS only, timeouts, at most 2 retries with a
 * growing pause, and a circuit breaker per service. Returns null on failure: the caller shows a
 * fallback, and a check that decides login, permission or payment treats null as "deny".
 *
 * Only for URLs written in the code. A URL typed by a visitor needs safe_fetch() from the recipes (SSRF).
 */
final class HttpClient
{
    private const RETRIES = 2;

    /** @param list<string> $headers e.g. ['Authorization: Bearer ' . Env::get('API_KEY')] */
    public function getJson(string $service, string $url, array $headers = []): ?array
    {
        $breaker = new CircuitBreaker($service);
        if ($breaker->isOpen()) {
            return null;
        }
        for ($attempt = 0; $attempt <= self::RETRIES; $attempt++) {
            if ($attempt > 0) {
                usleep(2 ** $attempt * 200_000); // 0.4 s, then 0.8 s
            }
            $ch = curl_init($url); // scan-ok: fixed URLs from the code only (see the class comment)
            curl_setopt_array($ch, [
                CURLOPT_RETURNTRANSFER => true,
                CURLOPT_PROTOCOLS_STR => 'https',
                CURLOPT_FOLLOWLOCATION => false,
                CURLOPT_CONNECTTIMEOUT => 3,
                CURLOPT_TIMEOUT => 8,
                CURLOPT_HTTPHEADER => $headers,
            ]);
            $body = curl_exec($ch);
            $status = (int) curl_getinfo($ch, CURLINFO_RESPONSE_CODE);
            if (is_string($body) && $status >= 200 && $status < 300) {
                $breaker->record(true);
                $data = json_decode($body, true);
                return is_array($data) ? $data : null;
            }
            if ($status >= 400 && $status < 500 && $status !== 429) {
                break; // our request is wrong: retrying will not help
            }
        }
        $breaker->record(false);
        return null;
    }
}

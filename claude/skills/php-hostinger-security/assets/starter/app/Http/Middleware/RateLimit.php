<?php
declare(strict_types=1);

namespace App\Http\Middleware;

use App\Core\Request;
use App\Core\Response;
use App\Services\RateLimiter;

/**
 * "rate:10,60" = at most 10 requests per IP to this route in 60 seconds. For public forms
 * (contact, sign-up, password reset). Login has its own per-account limit in AuthService.
 * If the database fails, the request fails too (fail closed), never passes unchecked.
 */
final class RateLimit implements Middleware
{
    private int $max;
    private int $seconds;

    public function __construct(?string $arg = null)
    {
        [$max, $seconds] = array_map('intval', explode(',', $arg ?? '30,60') + [1 => '60']);
        $this->max = max(1, $max);
        $this->seconds = max(1, $seconds);
    }

    public function handle(Request $request, callable $next): Response
    {
        $limiter = new RateLimiter();
        $key = 'route:' . $request->method . ' ' . $request->path . ':' . $request->ip;
        if ($limiter->tooMany($key, $this->max, $this->seconds)) {
            return Response::view('error', [
                'title' => 'Muitas tentativas',
                'message' => 'Muitas tentativas seguidas. Espere um pouco e tente de novo.',
            ], 429)->withHeader('Retry-After', (string) $this->seconds);
        }
        $limiter->hit($key);
        return $next($request);
    }
}

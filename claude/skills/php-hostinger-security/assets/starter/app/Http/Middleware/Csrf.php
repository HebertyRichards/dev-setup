<?php
declare(strict_types=1);

namespace App\Http\Middleware;

use App\Core\Request;
use App\Core\Response;
use App\Core\Session;

/** Every request that changes data (POST, PUT, PATCH, DELETE) carries the session's token. */
final class Csrf implements Middleware
{
    public function __construct(?string $arg = null)
    {
    }

    public function handle(Request $request, callable $next): Response
    {
        if (!in_array($request->method, ['GET', 'HEAD', 'OPTIONS'], true)) {
            Session::start();
            $expected = $_SESSION['csrf'] ?? '';
            if (!is_string($expected) || $expected === '' || !hash_equals($expected, (string) $request->input('csrf'))) {
                return Response::view('error', [
                    'title' => 'Sessão expirada',
                    'message' => 'A sessão expirou. Volte, recarregue a página e tente de novo.',
                ], 419);
            }
        }
        return $next($request);
    }
}

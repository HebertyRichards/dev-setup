<?php
declare(strict_types=1);

namespace App\Http\Middleware;

use App\Core\Request;
use App\Core\Response;
use App\Core\Session;
use App\Repositories\UserRepository;

/**
 * Who is logged in comes from the session, never from the request. A password change bumps
 * session_version, which logs out every other device on its next request.
 */
final class Auth implements Middleware
{
    public function __construct(?string $arg = null)
    {
    }

    public function handle(Request $request, callable $next): Response
    {
        Session::start();
        $userId = $_SESSION['user_id'] ?? null;
        $version = is_int($userId) ? (new UserRepository())->sessionVersion($userId) : null;
        if ($version === null || $version !== ($_SESSION['session_version'] ?? null)) {
            Session::destroy();
            return Response::redirect('/login');
        }
        return $next($request)->withHeader('Cache-Control', 'private, no-store');
    }
}

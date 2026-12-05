<?php
declare(strict_types=1);

use App\Http\Controllers\AdminController;
use App\Http\Controllers\AuthController;
use App\Http\Controllers\HealthController;
use App\Http\Controllers\HomeController;
use App\Http\Middleware\Auth;
use App\Http\Middleware\Csrf;
use App\Http\Middleware\RateLimit;

// Every route in one list: method, path ({id} = parameter), controller, middleware (outermost first).
// A route that changes data uses POST with 'csrf'; a page with private data uses 'auth'.
return [
    'middleware' => [
        'auth' => Auth::class,
        'csrf' => Csrf::class,
        'rate' => RateLimit::class,
    ],
    'routes' => [
        ['GET', '/', [HomeController::class, 'index']],
        ['GET', '/robots.txt', [HomeController::class, 'robots']],
        ['GET', '/health', [HealthController::class, 'show']],
        ['GET', '/login', [AuthController::class, 'form']],
        ['POST', '/login', [AuthController::class, 'login'], ['csrf', 'rate:30,60']],
        ['POST', '/logout', [AuthController::class, 'logout'], ['auth', 'csrf']],
        ['GET', '/admin', [AdminController::class, 'index'], ['auth']],
    ],
];

<?php
declare(strict_types=1);

namespace App\Http\Middleware;

use App\Core\Request;
use App\Core\Response;

interface Middleware
{
    /** $arg is the text after ":" in the route, e.g. "10,60" in "rate:10,60". */
    public function __construct(?string $arg = null);

    /** @param callable(Request): Response $next */
    public function handle(Request $request, callable $next): Response;
}

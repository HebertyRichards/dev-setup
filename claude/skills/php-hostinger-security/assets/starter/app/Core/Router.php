<?php
declare(strict_types=1);

namespace App\Core;

use App\Http\Middleware\Middleware;

final class Router
{
    /**
     * @param list<array{0: string, 1: string, 2: array{0: class-string, 1: string}, 3?: list<string>}> $routes
     *        [method, path with {params}, [Controller::class, 'method'], ['middleware', 'rate:10,60']]
     * @param array<string, class-string<Middleware>> $middleware name => class
     */
    public function __construct(private array $routes, private array $middleware)
    {
    }

    public function dispatch(Request $request): Response
    {
        $method = $request->method === 'HEAD' ? 'GET' : $request->method;
        $allowed = [];
        foreach ($this->routes as $route) {
            [$routeMethod, $pattern, $handler] = $route;
            $regex = '#^' . preg_replace('#\{(\w+)\}#', '(?P<$1>[^/]+)', $pattern) . '$#';
            if (!preg_match($regex, $request->path, $match)) {
                continue;
            }
            if ($routeMethod !== $method) {
                $allowed[] = $routeMethod;
                continue;
            }
            $request->params = array_filter($match, 'is_string', ARRAY_FILTER_USE_KEY);
            return $this->pipeline($route[3] ?? [], $handler)($request);
        }
        if ($allowed) {
            return Response::view('error', ['title' => 'Erro', 'message' => 'Método não permitido.'], 405)
                ->withHeader('Allow', implode(', ', array_unique($allowed)));
        }
        return Response::view('error', ['title' => 'Não encontrada', 'message' => 'Página não encontrada.'], 404);
    }

    /** Wraps the controller in its middleware, first name = outermost. */
    private function pipeline(array $names, array $handler): \Closure
    {
        [$class, $action] = $handler;
        $next = static fn (Request $r): Response => (new $class())->$action($r);
        foreach (array_reverse($names) as $name) {
            [$key, $arg] = array_pad(explode(':', $name, 2), 2, null);
            $layer = $this->middleware[$key] ?? throw new \LogicException("Unknown middleware: $key");
            $inner = $next;
            $next = static fn (Request $r): Response => (new $layer($arg))->handle($r, $inner);
        }
        return $next;
    }
}

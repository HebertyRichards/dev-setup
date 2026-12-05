<?php
declare(strict_types=1);

namespace App\Http\Controllers;

use App\Core\App;
use App\Core\Request;
use App\Core\Response;

final class HomeController
{
    public function index(Request $request): Response
    {
        return Response::view('home', ['title' => '']);
    }

    /** Demo: nothing is indexed. Live (APP_DEMO=0): everything except the admin area. */
    public function robots(Request $request): Response
    {
        return Response::text(App::isDemo()
            ? "User-agent: *\nDisallow: /\n"
            : "User-agent: *\nDisallow: /admin\nDisallow: /login\n");
    }
}

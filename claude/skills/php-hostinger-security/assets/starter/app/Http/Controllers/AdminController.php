<?php
declare(strict_types=1);

namespace App\Http\Controllers;

use App\Core\Request;
use App\Core\Response;

final class AdminController
{
    public function index(Request $request): Response
    {
        return Response::view('admin', ['title' => 'Painel']);
    }
}

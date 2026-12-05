<?php
declare(strict_types=1);

namespace App\Http\Controllers;

use App\Core\Request;
use App\Core\Response;
use App\Core\Session;
use App\Schemas\LoginSchema;
use App\Services\AuthService;

final class AuthController
{
    public function form(Request $request): Response
    {
        Session::start();
        if (isset($_SESSION['user_id'])) {
            return Response::redirect('/admin');
        }
        return Response::view('login', ['title' => 'Entrar', 'email' => '', 'errors' => []]);
    }

    public function login(Request $request): Response
    {
        [$data, $errors] = (new LoginSchema())->validate($request->all());
        if (!$errors) {
            $error = (new AuthService())->login($data['email'], $data['password'], $request->ip);
            if ($error === null) {
                return Response::redirect('/admin');
            }
            $errors = ['form' => $error];
        }
        return Response::view('login', ['title' => 'Entrar', 'email' => $data['email'], 'errors' => $errors], 422);
    }

    public function logout(Request $request): Response
    {
        (new AuthService())->logout();
        return Response::redirect('/');
    }
}

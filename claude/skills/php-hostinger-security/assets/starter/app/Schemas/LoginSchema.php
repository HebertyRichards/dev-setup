<?php
declare(strict_types=1);

namespace App\Schemas;

/** Login checks only the shape: the password policy applies when a password is created or changed. */
final class LoginSchema extends Schema
{
    protected function rules(): array
    {
        return [
            'email' => static fn (string $v): ?string =>
                filter_var($v, FILTER_VALIDATE_EMAIL) && strlen($v) <= 190 ? null : 'Informe um e-mail válido.',
            'password' => static fn (string $v): ?string =>
                $v !== '' && strlen($v) <= 200 ? null : 'Informe a senha.',
        ];
    }
}

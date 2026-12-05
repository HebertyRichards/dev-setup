<?php
declare(strict_types=1);

namespace App\Schemas;

/**
 * Password rule of the project: at least 8 characters with an uppercase letter, a lowercase
 * letter, a digit and a special character. At most 72 bytes, because bcrypt (password_hash's
 * default) ignores anything after that. Checked on the server when a password is created or changed.
 */
final class PasswordPolicy
{
    public const MIN = 8;
    public const MAX_BYTES = 72;

    /** @return list<string> what is missing, empty when the password is accepted */
    public static function errors(string $password): array
    {
        $errors = [];
        if (mb_strlen($password) < self::MIN) {
            $errors[] = 'ter pelo menos ' . self::MIN . ' caracteres';
        }
        if (strlen($password) > self::MAX_BYTES) {
            $errors[] = 'ter no máximo ' . self::MAX_BYTES . ' caracteres';
        }
        if (!preg_match('/\p{Lu}/u', $password)) {
            $errors[] = 'ter uma letra maiúscula';
        }
        if (!preg_match('/\p{Ll}/u', $password)) {
            $errors[] = 'ter uma letra minúscula';
        }
        if (!preg_match('/\d/', $password)) {
            $errors[] = 'ter um número';
        }
        if (!preg_match('/[^\p{L}\d]/u', $password)) {
            $errors[] = 'ter um caractere especial (ex.: ! @ # $ %)';
        }
        return $errors;
    }
}

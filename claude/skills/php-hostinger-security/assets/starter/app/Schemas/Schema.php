<?php
declare(strict_types=1);

namespace App\Schemas;

/**
 * A form's allow-list and validation in one place. Only the fields in rules() come out of
 * validate(): an extra field such as "role" or "price" sent by the browser is dropped
 * (mass assignment, parameter tampering). Prices, totals, roles and owners are set by the server.
 */
abstract class Schema
{
    /** @return array<string, callable(string): ?string> field => check that returns an error or null */
    abstract protected function rules(): array;

    /** @return array{0: array<string, string>, 1: array<string, string>} [clean data, errors] */
    public function validate(array $input): array
    {
        $data = [];
        $errors = [];
        foreach ($this->rules() as $field => $check) {
            $value = $input[$field] ?? '';
            $value = is_string($value) ? trim($value) : '';
            $error = $check($value);
            if ($error !== null) {
                $errors[$field] = $error;
            }
            $data[$field] = $value;
        }
        return [$data, $errors];
    }
}

<?php
declare(strict_types=1);

namespace App\Repositories;

use App\Core\Database;

/** All SQL for users lives here: prepared statements, named columns, never SELECT *. */
final class UserRepository
{
    /** @return array{id: int, password_hash: string, session_version: int}|null */
    public function findForLogin(string $email): ?array
    {
        $st = Database::pdo()->prepare('SELECT id, password_hash, session_version FROM users WHERE email = ?');
        $st->execute([$email]);
        $row = $st->fetch();
        return $row === false ? null : $row;
    }

    public function sessionVersion(int $id): ?int
    {
        $st = Database::pdo()->prepare('SELECT session_version FROM users WHERE id = ?');
        $st->execute([$id]);
        $value = $st->fetchColumn();
        return $value === false ? null : (int) $value;
    }

    public function emailExists(string $email): bool
    {
        $st = Database::pdo()->prepare('SELECT 1 FROM users WHERE email = ?');
        $st->execute([$email]);
        return $st->fetchColumn() !== false;
    }

    public function create(string $email, string $passwordHash): int
    {
        Database::pdo()->prepare('INSERT INTO users (email, password_hash) VALUES (?, ?)')
            ->execute([$email, $passwordHash]);
        return (int) Database::pdo()->lastInsertId();
    }

    public function updatePasswordHash(int $id, string $passwordHash): void
    {
        Database::pdo()->prepare('UPDATE users SET password_hash = ? WHERE id = ?')->execute([$passwordHash, $id]);
    }
}

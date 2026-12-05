<h1>Entrar</h1>
<?php if (isset($errors['form'])): ?>
<p class="alert" role="alert"><?= e($errors['form']) ?></p>
<?php endif; ?>
<form method="post" action="/login" class="form" novalidate>
    <?= csrf_field() ?>
    <label for="email">E-mail</label>
    <input id="email" name="email" type="email" autocomplete="username" required value="<?= e($email ?? '') ?>">
    <?php if (isset($errors['email'])): ?><p class="field-error"><?= e($errors['email']) ?></p><?php endif; ?>
    <label for="password">Senha</label>
    <input id="password" name="password" type="password" autocomplete="current-password" required>
    <?php if (isset($errors['password'])): ?><p class="field-error"><?= e($errors['password']) ?></p><?php endif; ?>
    <button type="submit">Entrar</button>
</form>

<h1>Painel</h1>
<p>Você entrou. As telas do painel entram aqui.</p>
<form method="post" action="/logout">
    <?= csrf_field() ?>
    <button type="submit">Sair</button>
</form>

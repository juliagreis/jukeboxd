const { test, expect } = require('@playwright/test');

// Usa a conta e os álbuns criados por priv/repo/seeds.exs.
const conta = { email: 'marina.a@jukeboxd.dev', senha: 'senha123' };

async function entrar(page) {
  await page.goto('/login.html');
  await page.locator('#email').fill(conta.email);
  await page.locator('#password').fill(conta.senha);
  await page.getByRole('button', { name: 'Entrar' }).click();
  await expect(page).toHaveURL(/index\.html$/);
}

async function abrirAlbum(page, titulo) {
  await page.goto('/search.html');
  await page.getByLabel('Termo de busca').fill(titulo);
  await page.getByRole('button', { name: 'Buscar', exact: true }).click();
  // a busca pode se atualizar sozinha com o que chega do MusicBrainz, então abre o álbum de título exato pela API
  const res = await page.request.get(`/api/search?type=albums&q=${encodeURIComponent(titulo)}`);
  const album = (await res.json()).data.albums.find(a => a.title === titulo);
  await page.goto(`/album.html?id=${album.id}`);
  await expect(page.getByRole('heading', { name: titulo })).toBeVisible();
}

test('o back-end recusa senha errada', async ({ page }) => {
  await page.goto('/login.html');
  await page.locator('#email').fill(conta.email);
  await page.locator('#password').fill('senha-errada');
  await page.getByRole('button', { name: 'Entrar' }).click();
  await expect(page.getByRole('alert')).toContainText('inválidos');
});

test('visitante encontra um álbum do banco e é convidado a entrar para avaliar', async ({ page }) => {
  await abrirAlbum(page, 'The Life of a Showgirl');
  await expect(page.getByRole('link', { name: 'Entre para avaliar' })).toBeVisible();
});

test('nota dada por quem entrou fica gravada depois de recarregar a página', async ({ page }) => {
  await entrar(page);
  await abrirAlbum(page, 'I Barely Know Her');
  await page.getByRole('button', { name: '3 estrelas' }).first().click({ position: { x: 20, y: 11 } });
  await expect(page.getByText('Avaliação salva: 3 de 5.')).toBeVisible();

  await page.reload();
  await expect(page.locator('#header-rating-input')).toHaveAttribute('data-value', '3');
});

test('quem já entrou não vê convite para criar conta e sai do cadastro', async ({ page }) => {
  await entrar(page);
  await expect(page.locator('[data-auth-visitor]:visible')).toHaveCount(0);
  await expect(page.getByRole('link', { name: 'Entrar' })).toBeHidden();

  await page.goto('/register.html');
  await expect(page).toHaveURL(/index\.html$/);
});

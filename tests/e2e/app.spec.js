const { test, expect } = require('@playwright/test');

const album = {
  id: 'album-1',
  title: 'Disco de Teste',
  artist: 'Banda Exemplo',
  artistId: 'artist-1',
  year: 2024,
  cover: '/images/cover-placeholder.svg',
  rating: 4.5,
  ratingsCount: 2,
  genre: 'rock',
};

test.beforeEach(async ({ page }) => {
  await page.route('https://fonts.googleapis.com/**', route => route.abort());
  await page.route('https://fonts.gstatic.com/**', route => route.abort());

  await page.route('**/api/**', async route => {
    const url = new URL(route.request().url());
    const pathname = url.pathname;

    if (pathname === '/api/csrf') {
      return route.fulfill({ json: { csrfToken: 'test-csrf' } });
    }
    if (pathname === '/api/auth/me') {
      return route.fulfill({ json: { user: null } });
    }
    if (pathname === '/api/genres') {
      return route.fulfill({ json: { data: ['rock', 'pop'] } });
    }
    if (pathname === '/api/search') {
      const type = url.searchParams.get('type') || 'albums';
      const query = (url.searchParams.get('q') || '').toLowerCase();
      const matches = type === 'albums' && (!query || album.title.toLowerCase().includes(query));
      return route.fulfill({
        json: {
          data: { [type]: matches ? [album] : [] },
          page: 1,
          hasMore: false,
          nextCursor: null,
        },
      });
    }
    if (pathname === '/api/auth/login' && route.request().method() === 'POST') {
      const { email, password } = route.request().postDataJSON();
      if (email === 'marina@example.com' && password === 'senha123') {
        return route.fulfill({ json: { user: { id: 'user-1', name: 'Marina', handle: '@marina' } } });
      }
      return route.fulfill({ status: 401, json: { error: 'E-mail ou senha inválidos.' } });
    }

    return route.fulfill({ json: { data: [] } });
  });
});

test('início mostra a navegação e abre a busca no catálogo', async ({ page }) => {
  await page.goto('/index.html');
  await expect(page.getByRole('heading', { name: 'Avalie e compartilhe o que você ouve.' })).toBeVisible();
  await page.getByRole('link', { name: 'Explorar catálogo' }).click();
  await expect(page).toHaveURL(/search\.html$/);
  await expect(page.getByRole('heading', { name: 'Buscar no catálogo' })).toBeVisible();
});

test('busca mostra o álbum encontrado e o estado vazio', async ({ page }) => {
  await page.goto('/search.html');
  await page.getByRole('button', { name: 'Buscar', exact: true }).click();
  await expect(page.getByRole('link', { name: /Disco de Teste/ })).toBeVisible();

  await page.getByLabel('Termo de busca').fill('sem correspondência');
  await page.getByRole('button', { name: 'Buscar', exact: true }).click();
  await expect(page.getByText(/Nenhum resultado em álbuns/)).toBeVisible();
});

test('login avisa quando e-mail ou senha estão errados', async ({ page }) => {
  await page.goto('/login.html');
  await page.locator('#email').fill('marina@example.com');
  await page.locator('#password').fill('senha-errada');
  await page.getByRole('button', { name: 'Entrar' }).click();
  await expect(page.getByRole('alert')).toContainText('inválidos');
});

test('login certo leva para a página inicial', async ({ page }) => {
  await page.goto('/login.html');
  await page.locator('#email').fill('marina@example.com');
  await page.locator('#password').fill('senha123');
  await page.getByRole('button', { name: 'Entrar' }).click();
  await expect(page).toHaveURL(/index\.html$/);
});

test.describe('página do álbum', () => {
  const user = { id: 'user-1', name: 'Marina', handle: '@marina' };

  // Registrada depois do beforeEach global, então tem prioridade sobre ele.
  async function mockAlbumApi(page, { loggedIn, favorited = false }) {
    const calls = [];
    await page.route('**/api/**', async route => {
      const request = route.request();
      const { pathname } = new URL(request.url());
      const method = request.method();
      if (method !== 'GET') calls.push({ method, pathname, body: request.postDataJSON() });

      if (pathname === '/api/csrf') return route.fulfill({ json: { csrfToken: 'test-csrf' } });
      if (pathname === '/api/auth/me') return route.fulfill({ json: { user: loggedIn ? user : null } });
      if (pathname === '/api/albums/album-1') {
        return route.fulfill({ json: { data: { ...album, userRating: 0, favorited } } });
      }
      if (pathname === '/api/albums/album-1/rating') {
        return route.fulfill({ json: { data: { value: request.postDataJSON()?.value ?? 0 } } });
      }
      if (pathname === '/api/albums/album-1/favorite') return route.fulfill({ json: { data: { favorited: method === 'PUT' } } });
      if (pathname === '/api/albums/album-1/reviews' && method === 'POST') {
        return route.fulfill({ status: 201, json: { data: { id: 'review-1', body: request.postDataJSON().body } } });
      }
      return route.fulfill({ json: { data: [] } });
    });
    return calls;
  }

  test('visitante vê o convite para entrar em vez dos controles de nota', async ({ page }) => {
    await mockAlbumApi(page, { loggedIn: false });
    await page.goto('/album.html?id=album-1');
    await expect(page.getByRole('heading', { name: 'Disco de Teste' })).toBeVisible();
    const login = page.getByRole('link', { name: 'Entre para avaliar' });
    await expect(login).toHaveAttribute('href', /login\.html\?next=/);
    await expect(page.locator('#header-rating-input')).toHaveCount(0);
  });

  test('usuária logada avalia o álbum e a nota é enviada à API', async ({ page }) => {
    const calls = await mockAlbumApi(page, { loggedIn: true });
    await page.goto('/album.html?id=album-1');
    await page.getByRole('button', { name: '4 estrelas' }).first().click({ position: { x: 20, y: 11 } });
    await expect(page.getByText('Avaliação salva: 4 de 5.')).toBeVisible();
    expect(calls).toContainEqual({ method: 'PUT', pathname: '/api/albums/album-1/rating', body: { value: 4 } });
  });

  test('favoritar e desfavoritar alternam o botão e chamam a API', async ({ page }) => {
    const calls = await mockAlbumApi(page, { loggedIn: true });
    await page.goto('/album.html?id=album-1');
    const favorite = page.locator('#fav-btn');
    await expect(favorite).toHaveText(/Favoritar/);
    await favorite.click();
    await expect(favorite).toHaveText(/Favoritado/);
    await expect(favorite).toHaveAttribute('aria-pressed', 'true');
    await favorite.click();
    await expect(favorite).toHaveText(/Favoritar/);
    expect(calls.filter(c => c.pathname.endsWith('/favorite')).map(c => c.method)).toEqual(['PUT', 'DELETE']);
  });

  test('resenha sem texto ou sem nota mostra erros e não chama a API', async ({ page }) => {
    const calls = await mockAlbumApi(page, { loggedIn: true });
    await page.goto('/album.html?id=album-1');
    await page.getByRole('button', { name: 'Publicar resenha' }).click();
    await expect(page.getByText('Escreva sua resenha.')).toBeVisible();
    await expect(page.getByText(/Escolha uma nota de 0,5 a 5 estrelas/)).toBeVisible();
    expect(calls.some(c => c.pathname.endsWith('/reviews'))).toBe(false);
  });

  test('resenha com texto e nota é publicada', async ({ page }) => {
    const calls = await mockAlbumApi(page, { loggedIn: true });
    await page.goto('/album.html?id=album-1');
    await page.locator('#review-body').fill('Álbum excelente do começo ao fim.');
    await page.locator('#review-rating-input button').nth(3).click({ position: { x: 20, y: 11 } });
    await page.getByRole('button', { name: 'Publicar resenha' }).click();
    await expect(page.getByText('Resenha publicada.')).toBeVisible();
    const review = calls.find(c => c.pathname === '/api/albums/album-1/reviews');
    expect(review.body).toEqual({ body: 'Álbum excelente do começo ao fim.' });
    await expect(page.locator('#review-body')).toHaveValue('');
  });
});

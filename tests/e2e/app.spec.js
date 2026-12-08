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

test('home exposes the main navigation and opens catalog search', async ({ page }) => {
  await page.goto('/index.html');
  await expect(page.getByRole('heading', { name: 'Avalie e compartilhe o que você ouve.' })).toBeVisible();
  await page.getByRole('link', { name: 'Explorar catálogo' }).click();
  await expect(page).toHaveURL(/search\.html$/);
  await expect(page.getByRole('heading', { name: 'Buscar no catálogo' })).toBeVisible();
});

test('search displays a matching album and an empty state', async ({ page }) => {
  await page.goto('/search.html');
  await page.getByRole('button', { name: 'Buscar', exact: true }).click();
  await expect(page.getByRole('link', { name: /Disco de Teste/ })).toBeVisible();

  await page.getByLabel('Termo de busca').fill('sem correspondência');
  await page.getByRole('button', { name: 'Buscar', exact: true }).click();
  await expect(page.getByText(/Nenhum resultado em álbuns/)).toBeVisible();
});

test('login reports rejected credentials', async ({ page }) => {
  await page.goto('/login.html');
  await page.locator('#email').fill('marina@example.com');
  await page.locator('#password').fill('senha-errada');
  await page.getByRole('button', { name: 'Entrar' }).click();
  await expect(page.getByRole('alert')).toContainText('inválidos');
});

test('successful login redirects to the home page', async ({ page }) => {
  await page.goto('/login.html');
  await page.locator('#email').fill('marina@example.com');
  await page.locator('#password').fill('senha123');
  await page.getByRole('button', { name: 'Entrar' }).click();
  await expect(page).toHaveURL(/index\.html$/);
});

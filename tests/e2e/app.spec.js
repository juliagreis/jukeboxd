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

test('busca mostra aviso de importação e atualiza a lista quando chegam novos resultados', async ({ page }) => {
  let calls = 0;
  await page.route('**/api/search*', route => {
    calls += 1;
    const albums = calls < 2 ? [] : [{ id: 'novo-1', title: 'Álbum Importado', artist: 'Quem Importa', year: 2020, genre: '', cover: '', rating: 0, ratingsCount: 0 }];
    return route.fulfill({ json: { data: { albums }, page: 1, hasMore: false, nextCursor: null, importing: calls < 2 } });
  });
  await page.goto('/search.html?q=importar');
  // ainda importando e sem nada: carrega, sem dizer que não achou
  await expect(page.getByText('Procurando “importar”…')).toBeVisible();
  await expect(page.getByText(/Nenhum resultado/)).toHaveCount(0);
  await expect(page.getByRole('link', { name: /Álbum Importado/ })).toBeVisible({ timeout: 8000 });
  await expect(page.getByText('Procurando “importar”…')).toBeHidden();
});

test('busca só diz que não achou depois que a importação termina', async ({ page }) => {
  let calls = 0;
  await page.route('**/api/search*', route => {
    calls += 1;
    return route.fulfill({ json: { data: { albums: [] }, page: 1, hasMore: false, nextCursor: null, importing: calls < 2 } });
  });
  await page.goto('/search.html?q=cinema%203000');
  await expect(page.getByText('Procurando “cinema 3000”…')).toBeVisible();
  await expect(page.getByText('Nenhum resultado em álbuns para “cinema 3000”.')).toBeVisible({ timeout: 8000 });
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

test.describe('início logado', () => {
  const user = { id: 'user-1', name: 'Marina', handle: '@marina' };
  const bia = { id: 'user-2', name: 'Bia', handle: '@bia', avatar: '/images/cover-placeholder.svg' };
  const meta = { albumId: 'album-1', title: 'Disco de Teste', artist: 'Banda Exemplo', cover: '/images/cover-placeholder.svg', rating: 4 };
  const feed = [{
    id: 'a1', actor: bia, verb: 'reviewed', targetType: 'review', targetId: 'review-9', insertedAt: new Date().toISOString(),
    metadata: { ...meta, excerpt: 'x'.repeat(250) }, review: { id: 'review-9', likesCount: 2, commentsCount: 0, liked: false },
  }];

  test('feed mostra 15 novidades e Ver mais traz as próximas', async ({ page }) => {
    const many = Array.from({ length: 20 }, (_, i) => ({
      ...feed[0], id: `a${i}`, targetId: `review-${i}`, review: { ...feed[0].review, id: `review-${i}` },
    }));
    await page.route('**/api/**', route => {
      const { pathname } = new URL(route.request().url());
      if (pathname === '/api/csrf') return route.fulfill({ json: { csrfToken: 'test-csrf' } });
      if (pathname === '/api/auth/me') return route.fulfill({ json: { user } });
      if (pathname === '/api/home') return route.fulfill({ json: { feed: many, popular: [], newest: [], recommendations: [], suggestions: [], lastRating: null } });
      return route.fulfill({ json: { data: [] } });
    });
    await page.goto('/index.html');
    await expect(page.locator('#feed-list .feed-item')).toHaveCount(15);
    await page.getByRole('button', { name: 'Ver mais' }).click();
    await expect(page.locator('#feed-list .feed-item')).toHaveCount(20);
    await expect(page.getByRole('button', { name: 'Ver mais' })).toBeHidden();
  });

  test('feed mostra trecho da resenha, estrelas e Curtir', async ({ page }) => {
    const calls = [];
    await page.route('**/api/**', async route => {
      const { pathname } = new URL(route.request().url());
      const method = route.request().method();
      if (method !== 'GET') calls.push({ method, pathname });
      if (pathname === '/api/csrf') return route.fulfill({ json: { csrfToken: 'test-csrf' } });
      if (pathname === '/api/auth/me') return route.fulfill({ json: { user } });
      if (pathname === '/api/home') return route.fulfill({ json: { feed, popular: [], newest: [], recommendations: [], suggestions: [], lastRating: null } });
      if (pathname === '/api/reviews/review-9/like') return route.fulfill({ json: { data: { liked: true, likesCount: 3 } } });
      return route.fulfill({ json: { data: [] } });
    });
    await page.goto('/index.html');
    await expect(page.getByRole('heading', { name: 'Avalie e compartilhe o que você ouve.' })).toBeHidden();
    await expect(page.getByRole('heading', { name: 'Avalie seu primeiro álbum' })).toBeVisible();
    await expect(page.getByText('Você já segue todo mundo por aqui.')).toBeVisible();
    await expect(page.locator('.feed-item__quote')).toHaveText('x'.repeat(200) + '…');
    await expect(page.locator('.feed-item time')).toHaveText('agora');
    await expect(page.locator('.feed-item .user-link')).toHaveAttribute('href', /profile\.html\?handle=bia/);
    await page.getByRole('button', { name: /Curtir/ }).click();
    await expect(page.getByRole('button', { name: '3 curtidas', exact: true })).toBeVisible();
    expect(calls).toContainEqual({ method: 'PUT', pathname: '/api/reviews/review-9/like' });
  });

  test('sugestões têm Seguir inline', async ({ page }) => {
    const calls = [];
    await page.route('**/api/**', async route => {
      const { pathname } = new URL(route.request().url());
      if (route.request().method() !== 'GET') calls.push(pathname);
      if (pathname === '/api/csrf') return route.fulfill({ json: { csrfToken: 'test-csrf' } });
      if (pathname === '/api/auth/me') return route.fulfill({ json: { user } });
      if (pathname === '/api/home') return route.fulfill({ json: { feed: [], popular: [], newest: [], recommendations: [], suggestions: [bia], lastRating: null } });
      return route.fulfill({ json: { data: [] } });
    });
    await page.goto('/index.html');
    await page.getByRole('button', { name: 'Seguir' }).click();
    await expect(page.getByRole('button', { name: 'Seguindo' })).toBeVisible();
    expect(calls).toContain('/api/users/bia/follow');
  });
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

  test('logada vê quem ela segue que ouviu o álbum', async ({ page }) => {
    await mockAlbumApi(page, { loggedIn: true });
    await page.route('**/api/albums/album-1/friends', route => route.fulfill({ json: { data: [{ user: { id: 'user-2', name: 'Bia', handle: '@bia', avatar: '/images/cover-placeholder.svg' }, rating: 4.5 }] } }));
    await page.goto('/album.html?id=album-1');
    await expect(page.getByRole('heading', { name: 'Seus amigos ouviram' })).toBeVisible();
    await expect(page.getByRole('link', { name: 'Perfil de Bia' })).toHaveAttribute('href', /handle=bia$/);
  });

  test('número de curtidas da resenha abre quem curtiu, com Seguir', async ({ page }) => {
    await mockAlbumApi(page, { loggedIn: true });
    const bia = { id: 'user-2', name: 'Bia', handle: '@bia', following: false };
    await page.route('**/api/albums/album-1/reviews', route => route.fulfill({ json: { data: [
      { id: 'r1', userId: 'user-9', user: { id: 'user-9', name: 'Caio', handle: '@caio' }, body: 'Muito bom', rating: 4, date: new Date().toISOString(), likesCount: 1, commentsCount: 0, liked: false },
      { id: 'r2', userId: 'user-8', user: { id: 'user-8', name: 'Dani', handle: '@dani' }, body: 'Ok', rating: 3, date: new Date().toISOString(), likesCount: 0, commentsCount: 0, liked: false },
    ] } }));
    await page.route('**/api/reviews/r1/likes', route => route.fulfill({ json: { data: [bia] } }));
    await page.route('**/api/users/bia/follow', route => route.fulfill({ json: { data: { following: true } } }));
    await page.goto('/album.html?id=album-1');
    await expect(page.getByRole('button', { name: '1 curtida', exact: true })).toHaveCount(1);
    await expect(page.locator('[data-likers]')).toHaveCount(1);
    await page.getByRole('button', { name: '1 curtida', exact: true }).click();
    const dialog = page.getByRole('dialog');
    await expect(dialog.getByRole('heading', { name: 'Curtidas' })).toBeVisible();
    await expect(dialog.getByRole('link', { name: 'Bia @bia' })).toBeVisible();
    await dialog.getByRole('button', { name: 'Seguir' }).click();
    await expect(dialog.getByRole('button', { name: 'Seguindo' })).toBeVisible();
  });

  test('o ano do álbum é link para a busca por ano', async ({ page }) => {
    await mockAlbumApi(page, { loggedIn: false });
    await page.goto('/album.html?id=album-1');
    await expect(page.getByRole('link', { name: '2024', exact: true })).toHaveAttribute('href', 'search.html?type=albums&year=2024');
  });

  test('busca por ano mostra o chip removível e repassa year à API', async ({ page }) => {
    const years = [];
    await page.route('**/api/search*', route => { years.push(new URL(route.request().url()).searchParams.get('year')); return route.fulfill({ json: { data: { albums: [album] }, page: 1, hasMore: false, nextCursor: null } }); });
    await page.goto('/search.html?type=albums&year=2024');
    await expect(page.getByRole('button', { name: /Remover filtro do ano 2024/ })).toBeVisible();
    await expect.poll(() => years).toContain('2024');
    await page.getByRole('button', { name: /Remover filtro do ano 2024/ }).click();
    await expect(page.locator('#year-filter-group')).toBeHidden();
    await expect.poll(() => years.at(-1)).toBeFalsy();
  });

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

  test('sem nota: mostra "sem notas ainda" e esconde Remover nota até avaliar', async ({ page }) => {
    await mockAlbumApi(page, { loggedIn: true });
    await page.route('**/api/albums/album-1', route => route.fulfill({ json: { data: { ...album, rating: 0, ratingsCount: 0, userRating: 0 } } }));
    await page.goto('/album.html?id=album-1');
    await expect(page.locator('#stat-rating-box')).toContainText('sem notas ainda');
    await expect(page.getByRole('button', { name: 'Remover nota' })).toBeHidden();
    await page.getByRole('button', { name: '4 estrelas' }).first().click({ position: { x: 20, y: 11 } });
    await expect(page.getByRole('button', { name: 'Remover nota' })).toBeVisible();
  });

  test('registrar escuta com nota grava a nota junto no diário', async ({ page }) => {
    const calls = await mockAlbumApi(page, { loggedIn: true });
    await page.goto('/album.html?id=album-1');
    await page.getByRole('button', { name: /Registrar escuta/ }).click();
    await page.getByLabel('Nota (opcional)').selectOption('4.5');
    await page.getByRole('button', { name: 'Registrar', exact: true }).click();
    await expect(page.getByText('Escuta e nota registradas.')).toBeVisible();
    expect(calls.find(c => c.method === 'POST' && c.pathname === '/api/diary').body.rating).toBe(4.5);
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

test.describe('perfil e sino', () => {
  const me = { id: 'user-1', name: 'Marina', handle: '@marina' };
  const theo = { id: 'user-3', name: 'Theo', handle: '@theo.f', counts: { diary: 0, followers: 1, following: 0 }, following: false };
  const bia = { id: 'user-2', name: 'Bia', handle: '@bia', following: false };
  const rated = (id, title, year, userRating) => ({ id, title, artist: 'X', year, cover: '/images/cover-placeholder.svg', userRating });

  let followerCount = 1;
  async function mock(page, notes) {
    let unread = notes.length;
    await page.route('**/api/**', async route => {
      const { pathname } = new URL(route.request().url());
      if (pathname === '/api/csrf') return route.fulfill({ json: { csrfToken: 'test-csrf' } });
      if (pathname === '/api/auth/me') return route.fulfill({ json: { user: me, unreadNotifications: unread } });
      if (pathname === '/api/users/theo.f/page') {
        const ratings = { data: [rated('a1', 'Velho', 2020, 5), rated('a2', 'Novo', 2024, 3.5), rated('a3', 'Novo 2', 2024, 5)], hasMore: false, genres: [], total: 3 };
        const empty = { data: [] };
        return route.fulfill({ json: { data: { user: { ...theo, counts: { ...theo.counts, followers: followerCount } }, ratings, diary: empty, reviews: empty, favorites: empty, lists: empty, followedLists: empty, followers: { data: [bia] }, following: empty, compatibility: { data: { score: 82, common: 5, shared: [rated('a1', 'Velho', 2020, 5)] } } } } });
      }
      if (pathname === '/api/users/theo.f') return route.fulfill({ json: { data: theo } });
      if (pathname === '/api/users/theo.f/ratings') return route.fulfill({ json: { data: [rated('a1', 'Velho', 2020, 5), rated('a2', 'Novo', 2024, 3.5), rated('a3', 'Novo 2', 2024, 5)], hasMore: false, genres: [], total: 3 } });
      if (pathname === '/api/users/theo.f/followers') return route.fulfill({ json: { data: [bia] } });
      if (pathname === '/api/users/theo.f/compatibility') return route.fulfill({ json: { data: { score: 82, common: 5, shared: [rated('a1', 'Velho', 2020, 5)] } } });
      if (pathname === '/api/users/bia/follow') return route.fulfill({ json: { data: { following: true } } });
      if (pathname === '/api/notifications') return route.fulfill({ json: { data: notes.map(n => ({ ...n, read: unread === 0 })), unreadCount: unread } });
      if (pathname === '/api/notifications/read') { unread = 0; return route.fulfill({ json: { data: { unreadCount: 0 } } }); }
      return route.fulfill({ json: { data: [] } });
    });
  }

  test('contagem de seguidores no singular e no plural', async ({ page }) => {
    await mock(page, []);
    await page.goto('/profile.html?handle=theo.f');
    await expect(page.locator('#open-followers')).toHaveText(/^1\s*seguidor$/);
    followerCount = 2;
    await page.reload();
    await expect(page.locator('#open-followers')).toHaveText(/^2\s*seguidores$/);
    followerCount = 1;
  });

  test('compatibilidade, diálogo de seguidores e Estante por ano', async ({ page }) => {
    await mock(page, []);
    await page.goto('/profile.html?handle=theo.f');
    await expect(page.getByText('Compatibilidade: 82%')).toBeVisible();
    const open = page.getByRole('button', { name: /1\s*seguidor$/ });
    await expect(page.locator('.profile-head__stats li').first()).toContainText('avaliações');
    await open.click();
    const dialog = page.getByRole('dialog');
    await expect(dialog.getByText('@bia')).toBeVisible();
    await dialog.getByRole('button', { name: 'Seguir' }).click();
    await expect(dialog.getByRole('button', { name: 'Seguindo' })).toBeVisible();
    await page.keyboard.press('Escape');
    await expect(dialog).toBeHidden();
    await expect(open).toBeFocused();
    await page.getByRole('tab', { name: 'Estante' }).click();
    await expect(page.getByRole('heading', { name: '5 estrelas', exact: true })).toBeVisible();
    await page.locator('#shelf-group').selectOption('year');
    await expect(page.locator('.shelf-group h3')).toHaveText(['2024', '2020']);
  });

  test('sino mostra o selo, lista as frases e zera ao marcar como lidas', async ({ page }) => {
    const at = new Date().toISOString();
    await mock(page, [
      { id: 'n1', type: 'follow', insertedAt: at, actor: bia, review: null },
      { id: 'n2', type: 'review_like', insertedAt: at, actor: bia, review: { id: 'r1', albumId: 'album-1', albumTitle: 'Disco de Teste' } },
      { id: 'n3', type: 'list_item', insertedAt: at, actor: bia, review: null, list: { id: 'l9', title: 'Synth-pop essencial' }, album: { id: 'a9', title: 'Fita Cassete' } },
    ]);
    await page.goto('/index.html');
    await expect(page.locator('.bell__badge')).toHaveText('3');
    await page.getByRole('button', { name: /Notificações/ }).click();
    await expect(page.getByText('Bia começou a seguir você')).toBeVisible();
    await expect(page.getByText('Bia curtiu sua resenha de Disco de Teste')).toBeVisible();
    await expect(page.getByText('Bia adicionou Fita Cassete à lista Synth-pop essencial')).toBeVisible();
    await expect(page.locator('.bell__list a[href="list-detail.html?id=l9"]')).toHaveCount(1);
    await page.getByRole('button', { name: 'Marcar todas como lidas' }).click();
    await expect(page.locator('.bell__badge')).toBeHidden();
    await page.keyboard.press('Escape');
    await expect(page.locator('.bell__panel')).toBeHidden();
  });
});

test('aba Seguindo mostra as listas seguidas', async ({ page }) => {
  const seguida = { id: 'l7', title: 'Synth-pop essencial', isPublic: true, likesCount: 3, itemsCount: 4, userId: 'u2', cover: null };
  await page.route('**/api/**', route => {
    const url = new URL(route.request().url());
    if (url.pathname === '/api/csrf') return route.fulfill({ json: { csrfToken: 'x' } });
    if (url.pathname === '/api/auth/me') return route.fulfill({ json: { user: { id: 'u1', name: 'Marina', handle: '@marina.a' } } });
    if (url.pathname === '/api/lists') return route.fulfill({ json: { data: url.searchParams.get('filter') === 'following' ? [seguida] : [] } });
    return route.fulfill({ json: { data: [] } });
  });
  await page.goto('/lists.html');
  await page.getByRole('tab', { name: 'Seguindo' }).click();
  await expect(page.locator('.list-card__title')).toHaveText('Synth-pop essencial');
});

test('visitante vê o convite na aba Seguindo', async ({ page }) => {
  await page.route('**/api/**', route => {
    const { pathname } = new URL(route.request().url());
    if (pathname === '/api/csrf') return route.fulfill({ json: { csrfToken: 'x' } });
    if (pathname === '/api/auth/me') return route.fulfill({ status: 401, json: { error: { message: 'Não autenticado' } } });
    return route.fulfill({ json: { data: [] } });
  });
  await page.goto('/lists.html');
  await page.getByRole('tab', { name: 'Seguindo' }).click();
  await expect(page.getByText('Entre para ver as listas que você segue.')).toBeVisible();
});

test('dono da lista troca a capa, remove e edita o nome', async ({ page }) => {
  const owner = { id: 'u1', name: 'Marina', handle: '@marina.a', avatar: '/images/avatar-placeholder.svg' };
  const list = { id: 'l1', title: 'Minha lista', description: '', isPublic: true, likesCount: 0, itemsCount: 0, userId: 'u1', cover: null, user: owner, items: [], liked: false, following: false };
  await page.route('**/api/**', route => {
    const { pathname } = new URL(route.request().url());
    const method = route.request().method();
    if (pathname === '/api/csrf') return route.fulfill({ json: { csrfToken: 't' } });
    if (pathname === '/api/auth/me') return route.fulfill({ json: { user: owner } });
    if (pathname === '/api/lists/l1/cover') { list.cover = method === 'POST' ? '/images/cover-placeholder.svg' : null; return route.fulfill({ json: { data: list } }); }
    if (pathname === '/api/lists/l1' && method === 'PATCH') { list.title = route.request().postDataJSON().title; return route.fulfill({ json: { data: list } }); }
    if (pathname === '/api/lists/l1') return route.fulfill({ json: { data: list } });
    return route.fulfill({ json: { data: [] } });
  });
  await page.goto('/list-detail.html?id=l1');
  // lista vazia e sem capa própria: uma das fotos do projeto
  await expect(page.locator('.list-detail-head__art img')).toHaveAttribute('src', /^images\/lists\/.+\.jpg$/);
  await page.locator('#list-cover-upload').setInputFiles({ name: 'c.png', mimeType: 'image/png', buffer: Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]) });
  await expect(page.getByText('Capa atualizada.')).toBeVisible();
  await expect(page.locator('.list-detail-head__art img')).toHaveAttribute('src', '/images/cover-placeholder.svg');
  await page.getByRole('button', { name: 'Remover capa' }).click();
  await expect(page.getByText('Capa removida.')).toBeVisible();
  await expect(page.locator('.list-detail-head__art img')).toHaveAttribute('src', /^images\/lists\/.+\.jpg$/);
  await page.getByRole('button', { name: 'Editar nome e descrição' }).click();
  await page.getByRole('dialog').locator('[name="title"]').fill('Nome novo');
  await page.getByRole('button', { name: 'Salvar alterações' }).click();
  await expect(page.getByRole('heading', { name: 'Nome novo' })).toBeVisible();
});

test('escapeHTML escapa aspas para uso dentro de atributos', async ({ page }) => {
  await page.goto('/index.html');
  const out = await page.evaluate(() => escapeHTML(`" onmouseover=alert(1) x='<b>`));
  expect(out).toBe('&quot; onmouseover=alert(1) x=&#39;&lt;b&gt;');
});

test.describe('Spotify', () => {
  const me = { id: 'u1', name: 'Marina', handle: '@marina.a' };
  const mockApi = (page, extra) => page.route('**/api/**', route => {
    const { pathname } = new URL(route.request().url());
    if (pathname === '/api/csrf') return route.fulfill({ json: { csrfToken: 'x' } });
    if (pathname === '/api/auth/me') return route.fulfill({ json: { user: me, unreadNotifications: 0, spotify: extra['/api/spotify/status'] } });
    if (pathname === '/api/users/marina.a/page') return route.fulfill({ json: { data: { user: { ...me, joined: '2026' }, ratings: { data: [], hasMore: false, total: 0 }, diary: { data: [] }, reviews: { data: [] }, favorites: { data: [] }, lists: { data: [] }, followedLists: { data: [] }, followers: { data: [] }, following: { data: [] }, compatibility: null } } });
    if (extra[pathname]) return route.fulfill({ json: extra[pathname] });
    return route.fulfill({ json: { data: [] } });
  });

  test('perfil mostra o botão Conectar discreto quando disponível e não conectado', async ({ page }) => {
    await mockApi(page, { '/api/spotify/status': { available: true, connected: false, displayName: null } });
    await page.goto('/profile.html?spotify=conectado');
    await expect(page.getByRole('link', { name: 'Conectar Spotify' })).toHaveAttribute('href', '/api/spotify/connect');
    await expect(page.getByRole('tab', { name: 'Spotify' })).toBeHidden();
    await expect(page.getByText('Spotify conectado.')).toBeVisible();
    await expect(page).toHaveURL(/\/profile\.html$/);
  });

  test('perfil sem Spotify configurado não mostra botão nem aba', async ({ page }) => {
    await mockApi(page, { '/api/spotify/status': { available: false, connected: false, displayName: null } });
    await page.goto('/profile.html');
    await expect(page.getByRole('heading', { name: 'Marina' })).toBeVisible();
    await expect(page.getByRole('tab', { name: 'Spotify' })).toBeHidden();
    await expect(page.getByRole('link', { name: 'Conectar Spotify' })).toBeHidden();
  });

  test('perfil conectado tem a aba Spotify com os ouvidos recentemente', async ({ page }) => {
    await mockApi(page, {
      '/api/spotify/status': { available: true, connected: true, displayName: 'Marina no Spotify' },
      '/api/spotify/recent': { items: [
        { artist: 'Banda Exemplo', albumTitle: 'Disco de Teste', cover: '/images/cover-placeholder.svg', playedAt: new Date().toISOString(), albumId: 'album-1', searchQuery: 'Disco de Teste Banda Exemplo' },
        { artist: 'Outra Banda', albumTitle: 'Fora', cover: '/images/cover-placeholder.svg', playedAt: new Date().toISOString(), albumId: null, searchQuery: 'Fora Outra Banda' },
      ] },
    });
    await page.goto('/profile.html');
    await expect(page.getByRole('link', { name: 'Conectar Spotify' })).toBeHidden();
    await page.getByRole('tab', { name: 'Spotify' }).click();
    await expect(page.getByRole('heading', { name: 'Álbuns ouvidos recentemente' })).toBeVisible();
    const rows = page.locator('.spotify-recent li a');
    await expect(rows).toHaveCount(2);
    await expect(rows.first()).toHaveAttribute('href', 'album.html?id=album-1');
    await expect(rows.nth(1)).toHaveAttribute('href', 'search.html?q=Fora%20Outra%20Banda');
    await expect(rows.first().locator('strong')).toHaveText('Disco de Teste');
    await expect(rows.first().locator('small')).toHaveText('Banda Exemplo');
    await expect(page.getByText('Conectado como Marina no Spotify.')).toBeVisible();
    await expect(page.getByRole('button', { name: 'Desconectar' })).toBeVisible();
  });

  test('aba Spotify mostra mensagem simples quando a API falha', async ({ page }) => {
    await page.route('**/api/spotify/recent', route => route.fulfill({ status: 502, json: { error: 'Spotify indisponível agora.' } }));
    await mockApi(page, { '/api/spotify/status': { available: true, connected: true, displayName: null } });
    await page.goto('/profile.html');
    await page.getByRole('tab', { name: 'Spotify' }).click();
    await expect(page.locator('#spotify-panel .empty-state')).toBeVisible();
  });

  test('home mostra "Avalie suas últimas escutas" com os álbuns ouvidos, sem repetir e sem capa vazia', async ({ page }) => {
    const cover = 'https://coverartarchive.org/release-group/x/front-250';
    const ouvido = (albumId, albumTitle) => ({ artist: 'Banda', albumTitle, cover, playedAt: '2026-12-10T10:00:00Z', albumId, searchQuery: `${albumTitle} Banda` });
    const paths = [];
    page.on('request', r => { const { pathname } = new URL(r.url()); if (pathname.startsWith('/api/')) paths.push(pathname); });
    await mockApi(page, {
      '/api/spotify/status': { available: true, connected: true, displayName: 'Marina' },
      '/api/spotify/recent': { items: [ouvido('album-1', 'Disco A'), ouvido('album-1', 'Disco A'), ouvido(null, 'Disco B'), { ...ouvido('album-9', 'Sem Capa'), cover: null }] },
    });
    await page.goto('/index.html');
    await expect(page.getByRole('heading', { name: 'Avalie suas últimas escutas' })).toBeVisible();
    const tiles = page.locator('#spotify-row a');
    await expect(tiles).toHaveCount(2);
    await expect(tiles.first()).toHaveAttribute('href', 'album.html?id=album-1');
    await expect(tiles.nth(1)).toHaveAttribute('href', 'search.html?q=Disco%20B%20Banda');
    // uma só chamada /api/home, e o Spotify sem status nem sugestões avulsos
    expect(paths.filter(p => p === '/api/home')).toHaveLength(1);
    expect(paths.filter(p => p === '/api/auth/me')).toHaveLength(1);
    for (const gone of ['/api/spotify/status', '/api/spotify/suggestions', '/api/notifications', '/api/feed', '/api/recommendations', '/api/users/suggestions']) expect(paths).not.toContain(gone);
    expect(paths).toContain('/api/spotify/recent');
  });

  test('home convida a conectar o Spotify numa linha quando disponível e não conectado', async ({ page }) => {
    await mockApi(page, { '/api/spotify/status': { available: true, connected: false, displayName: null } });
    await page.goto('/index.html');
    await expect(page.getByRole('heading', { name: 'Avalie suas últimas escutas' })).toBeVisible();
    await expect(page.getByRole('link', { name: 'Conecte o Spotify' })).toHaveAttribute('href', '/api/spotify/connect');
    await expect(page.locator('#spotify-row a')).toHaveCount(0);
  });

  test('home esconde a seção quando não há álbuns com capa', async ({ page }) => {
    await mockApi(page, {
      '/api/spotify/status': { available: true, connected: true, displayName: 'Marina' },
      '/api/spotify/recent': { items: [{ artist: 'X', albumTitle: 'Sem Capa', cover: null, albumId: null, searchQuery: 'x' }] },
    });
    const recentes = page.waitForResponse(r => r.url().includes('/api/spotify/recent'));
    await page.goto('/index.html');
    await recentes;
    await expect(page.locator('#spotify-section')).toBeHidden();
  });
});

test.describe('Cache de GETs (stale-while-revalidate)', () => {
  const me = { id: 'u1', name: 'Marina', handle: '@marina.a', email: 'm@x.dev' };
  const popular = [{ ...album, id: 'album-1' }];

  test('segunda visita à home desenha com o cache antes da rede responder', async ({ page }) => {
    let delay = 0;
    let homeCalls = 0;
    await page.route('**/api/**', async route => {
      const { pathname } = new URL(route.request().url());
      if (pathname === '/api/csrf') return route.fulfill({ json: { csrfToken: 'x' } });
      if (pathname === '/api/auth/me') return route.fulfill({ json: { user: me, unreadNotifications: 0 } });
      if (pathname === '/api/home') {
        homeCalls += 1;
        await new Promise(resolve => setTimeout(resolve, delay));
        return route.fulfill({ json: { popular, newest: [], recommendations: [], suggestions: [], lastRating: null, feed: [] } });
      }
      return route.fulfill({ json: { data: [] } });
    });
    await page.goto('/index.html');
    await expect(page.locator('#popular-list li')).toHaveCount(1);
    await page.goto('/lists.html'); // troca de tela
    delay = 2500;
    const start = Date.now();
    await page.goto('/index.html');
    await expect(page.locator('#popular-list li')).toHaveCount(1, { timeout: 1500 });
    expect(Date.now() - start).toBeLessThan(2000);
    await expect.poll(() => homeCalls).toBe(2); // e a rede foi consultada em paralelo
  });

  test('depois de dar nota, o álbum mostra a nota nova (cache limpo pela escrita)', async ({ page }) => {
    let rating = 4.5;
    let delay = 0;
    await page.route('**/api/**', async route => {
      const request = route.request();
      const { pathname } = new URL(request.url());
      if (pathname === '/api/csrf') return route.fulfill({ json: { csrfToken: 'x' } });
      if (pathname === '/api/auth/me') return route.fulfill({ json: { user: me, unreadNotifications: 0 } });
      if (pathname === '/api/albums/album-1/rating') { rating = 5; return route.fulfill({ json: { data: { value: 5 } } }); }
      if (pathname === '/api/albums/album-1') {
        await new Promise(resolve => setTimeout(resolve, delay));
        return route.fulfill({ json: { data: { ...album, rating, ratingsCount: 3, userRating: 0 } } });
      }
      return route.fulfill({ json: { data: [] } });
    });
    await page.goto('/album.html?id=album-1');
    await expect(page.locator('#stat-rating-box')).toContainText('4.5');
    await page.evaluate(() => Api.rateAlbum('album-1', 10));
    delay = 800;
    await page.goto('/album.html?id=album-1');
    await page.waitForTimeout(300);
    await expect(page.locator('#detail-head')).not.toContainText('4.5'); // sem cópia velha
    await expect(page.locator('#stat-rating-box')).toContainText('5.0');
  });

  test('voltar no navegador restaura a página do bfcache e a API não guarda erros', async ({ page }) => {
    let fail = true;
    await page.route('**/api/**', route => {
      const { pathname } = new URL(route.request().url());
      if (pathname === '/api/csrf') return route.fulfill({ json: { csrfToken: 'x' } });
      if (pathname === '/api/auth/me') return route.fulfill({ json: { user: null } });
      if (pathname === '/api/home') return fail ? route.fulfill({ status: 500, json: { error: 'x' } }) : route.fulfill({ json: { popular, newest: [], recommendations: [], suggestions: [], lastRating: null, feed: [] } });
      return route.fulfill({ json: { data: [] } });
    });
    await page.goto('/index.html');
    expect(await page.evaluate(() => Object.keys(sessionStorage).filter(k => k.includes('/home')))).toEqual([]);
    fail = false;
    await page.goto('/lists.html');
    await page.goBack();
    await expect(page.locator('#popular-list li')).toHaveCount(1);
    const type = await page.evaluate(() => performance.getEntriesByType('navigation')[0].type);
    expect(type).toBe('back_forward');
  });
});

test('capa quebrada do Cover Art Archive tenta a da Deezer e depois o placeholder', async ({ page }) => {
  const mbid = '0f0e0d0c-0b0a-0909-0808-070605040302';
  await page.route('https://coverartarchive.org/**', route => route.abort());
  await page.route(`**/api/covers/${mbid}`, route => route.fulfill({ status: 404, body: '' }));
  await page.goto('/index.html');
  const src = await page.evaluate(async (id) => {
    const img = document.createElement('img');
    document.body.appendChild(img);
    const seen = [];
    await new Promise(resolve => {
      new MutationObserver(() => { seen.push(img.getAttribute('src')); if (/placeholder/.test(img.src)) resolve(); }).observe(img, { attributes: true, attributeFilter: ['src'] });
      img.src = `https://coverartarchive.org/release-group/${id}/front-250`;
    });
    return seen;
  }, mbid);
  expect(src).toEqual([`https://coverartarchive.org/release-group/${mbid}/front-250`, `/api/covers/${mbid}`, 'images/cover-placeholder.svg']);
});

test('resumo do ano mostra a prévia, baixa a imagem e oferece atalhos sem o menu do sistema', async ({ page }) => {
  const stats = { year: 2026, listens: 3, albums: 2, artists: 2, averageRating: 4.5, listensByMonth: Array.from({ length: 12 }, (_, i) => ({ month: i + 1, count: i === 11 ? 3 : 0 })), topGenres: [{ name: 'MPB', pct: 100 }], topAlbums: [], topArtists: [], topRated: [] };
  await page.route('**/api/**', route => {
    const { pathname } = new URL(route.request().url());
    if (pathname === '/api/csrf') return route.fulfill({ json: { csrfToken: 'x' } });
    if (pathname === '/api/auth/me') return route.fulfill({ json: { user: { id: 'u1', name: 'Marina', handle: '@marina.a' }, unreadNotifications: 0, spotify: { available: false } } });
    if (pathname === '/api/me/stats') return route.fulfill({ json: { data: stats } });
    if (pathname === '/api/me/stats/years') return route.fulfill({ json: { data: [2026] } });
    return route.fulfill({ json: { data: [] } });
  });
  await page.addInitScript(() => Object.defineProperty(navigator, 'canShare', { value: undefined }));
  await page.goto('/stats.html');
  await expect(page.locator('#recap-preview')).toBeVisible();
  const download = page.waitForEvent('download');
  await page.getByRole('button', { name: 'Baixar imagem' }).click();
  expect((await download).suggestedFilename()).toBe('jukeboxd-2026.png');
  await page.getByRole('button', { name: 'Compartilhar' }).click();
  await expect(page.getByRole('link', { name: 'WhatsApp' })).toHaveAttribute('href', /^https:\/\/wa\.me\/\?text=Meu%202026/);
  await expect(page.getByRole('button', { name: 'Copiar link' })).toBeVisible();
  await expect(page.getByText('CSV')).toHaveCount(0);
});

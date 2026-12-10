/* ==========================================================================
   Jukeboxd: api.js
   Camada de comunicação com o back-end Phoenix (API JSON em /api).
   Carregue ANTES dos scripts de página:  <script src="js/api.js"></script>

   Endereço da API: por padrão http://localhost:4000/api. Para mudar, defina
   antes deste script:  <script>window.JUKEBOXD_API_BASE = 'https://meu-host/api'</script>
   ========================================================================== */
(function (global) {
  'use strict';

  const API_BASE = global.JUKEBOXD_API_BASE || '/api';
  let csrfToken = null;

  /* ---- sessão em memória; o cookie HttpOnly é a fonte de autenticação ---- */
  const Session = {
    get token() {
      return null;
    },
    get user() {
      return this._user || null;
    },
    get isLoggedIn() { return Boolean(this._user); },
    save(user) { this._user = user; },
    clear() {
      this._user = null;
    },
  };

  /* ---- cache de GETs no sessionStorage (stale-while-revalidate) ----------------
     Cada tela é um HTML, então a próxima página lê a cópia e desenha na hora; a rede segue em
     paralelo (ver Api.swr). Chave = caminho + query. Qualquer escrita bem-sucedida
     (POST/PUT/PATCH/DELETE) ou 401 limpa tudo, então nota, resenha e "seguir" aparecem certos. */
  const CACHE_PREFIX = 'jb:c:';
  const CACHE_TTL = 10 * 60 * 1000;
  const ME_TTL = 2 * 60 * 1000; // sessão e sino de notificações envelhecem mais rápido
  function store() { try { return global.sessionStorage; } catch (_) { return null; } }
  // sem id de pessoa na chave: trocar de conta passa por login/logout/401, que limpam tudo
  function cacheKey(url) { return CACHE_PREFIX + url.pathname + url.search; }
  function cacheRead(key, path) {
    try {
      const raw = store()?.getItem(key);
      if (!raw) return undefined;
      const entry = JSON.parse(raw);
      if (Date.now() - entry.t > (path === '/auth/me' ? ME_TTL : CACHE_TTL)) return undefined;
      return entry.d;
    } catch (_) { return undefined; }
  }
  function cacheWrite(key, data) {
    const ss = store();
    if (!ss) return;
    try { ss.setItem(key, JSON.stringify({ t: Date.now(), d: data })); } catch (_) { cacheClear(); } // cota cheia: recomeça vazio
  }
  function cacheClear() {
    const ss = store();
    if (!ss) return;
    try {
      Object.keys(ss).filter(k => k.startsWith(CACHE_PREFIX)).forEach(k => ss.removeItem(k));
    } catch (_) { /* ignora */ }
  }
  // true só durante a chamada síncrona de Api.swr: os GETs respondem do cache ou falham (miss)
  let cacheOnly = false;

  /* ---- erro padronizado ------------------------------------------------- */
  function fallbackMessage(status) {
    if (status === 401) return 'Faça login para continuar.';
    if (status === 403) return 'Você não tem permissão para fazer isso.';
    if (status === 404) return 'Recurso não encontrado.';
    if (status === 413) return 'O arquivo enviado é grande demais.';
    if (status === 429) return 'Muitas tentativas. Aguarde um pouco e tente novamente.';
    if (status >= 500) return 'O servidor encontrou um problema. Tente novamente em instantes.';
    return null;
  }

  class ApiError extends Error {
    constructor(status, payload) {
      const message = (payload && payload.error) || fallbackMessage(status) || 'Algo deu errado. Tente novamente.';
      super(message);
      this.status = status;
      // 422 -> { campo: ["mensagem", ...] }
      this.errors = (payload && payload.errors) || null;
    }
  }

  /* ---- requisição base --------------------------------------------------- */
  async function request(path, { method = 'GET', body, query } = {}) {
    const url = new URL(API_BASE + path, window.location.origin);
    if (query) {
      Object.entries(query).forEach(([key, value]) => {
        if (value !== undefined && value !== null && value !== '') url.searchParams.set(key, value);
      });
    }

    const isGet = method === 'GET';
    const key = isGet ? cacheKey(url) : null;
    if (isGet && cacheOnly) {
      const hit = cacheRead(key, path);
      if (hit === undefined) throw new Error('cache miss');
      return hit;
    }

    const headers = { Accept: 'application/json' };
    const isFormData = typeof FormData !== 'undefined' && body instanceof FormData;
    if (body !== undefined && !isFormData) headers['Content-Type'] = 'application/json';
    if (!['GET', 'HEAD'].includes(method) && !csrfToken) {
      try {
        const csrf = await fetch(API_BASE + '/csrf', { credentials: 'include', headers: { Accept: 'application/json' } });
        csrfToken = (await csrf.json()).csrfToken;
      } catch (_) {
        throw new ApiError(0, { error: 'Não foi possível conectar ao servidor. Verifique sua internet e tente de novo.' });
      }
    }
    if (csrfToken && !['GET', 'HEAD'].includes(method)) headers['x-csrf-token'] = csrfToken;

    let response;
    try {
      response = await fetch(url, {
        method,
        headers,
        body: body === undefined ? undefined : (isFormData ? body : JSON.stringify(body)),
        credentials: 'include',
      });
    } catch (_) {
      throw new ApiError(0, { error: 'Não foi possível conectar ao servidor. A API está rodando?' });
    }

    if (response.ok && !isGet && method !== 'HEAD') cacheClear();
    if (response.status === 204) return null;

    let payload = null;
    try { payload = await response.json(); } catch (_) { /* corpo vazio */ }

    // token expirado/inválido: limpa a sessão para o front voltar ao estado de visitante
    if (response.status === 401) { Session.clear(); cacheClear(); }

    if (!response.ok) throw new ApiError(response.status, payload);
    if (isGet) cacheWrite(key, payload); // erros nunca entram no cache
    return payload;
  }

  let touched = false; // a pessoa já interagiu: não recarregar por baixo dela
  ['pointerdown', 'keydown'].forEach(type => global.addEventListener(type, () => { touched = true; }, { once: true, capture: true }));

  /* ---- endpoints ---------------------------------------------------------- */
  const Api = {
    // autenticação
    register: async (data) => { const response = await request('/auth/register', { method: 'POST', body: data }); Session.save(response.user); return response; },
    login: async (email, password) => { const response = await request('/auth/login', { method: 'POST', body: { email, password } }); Session.save(response.user); return response; },
    me: () => {
      // com cópia recente o cabeçalho desenha logado na hora; se a rede discordar, recarrega uma vez
      const hit = cacheRead(cacheKey(new URL(API_BASE + '/auth/me', global.location.origin)), '/auth/me');
      const net = request('/auth/me');
      if (hit === undefined) return net;
      net.then(fresh => { if ((fresh.user?.id || null) !== (hit.user?.id || null)) global.location.reload(); }, () => {});
      return Promise.resolve(hit);
    },
    /* Stale-while-revalidate: `call()` deve disparar seus GETs de forma síncrona (ex.: Api.home()).
       Havendo cópia de tudo, `render(copia)` roda já e a rede segue em paralelo; chegando algo
       diferente, `render(novo)` roda de novo (a render precisa ser idempotente) ou, com
       `{ rerender: false }`, a página recarrega uma vez se a pessoa ainda não mexeu nela. */
    async swr(call, render, { rerender = true } = {}) {
      let cached;
      cacheOnly = true;
      try { cached = call(); } finally { cacheOnly = false; }
      try { cached = await cached; } catch (_) { cached = undefined; }
      const fresh = call();
      if (cached === undefined) return render(await fresh);
      fresh.then(next => {
        const ss = store();
        if (JSON.stringify(next) === JSON.stringify(cached)) { ss?.removeItem('jb:rl'); return; }
        if (rerender) return render(next);
        // um recarregamento por vez: se a resposta nunca estabiliza, não entra em laço
        if (touched || ss?.getItem('jb:rl') === global.location.href) { ss?.removeItem('jb:rl'); return; }
        ss?.setItem('jb:rl', global.location.href);
        global.location.reload();
      }, () => {});
      return render(cached);
    },
    logout: async () => { await request('/auth/logout', { method: 'DELETE', body: {} }); Session.clear(); },
    updateProfile: (data) => request('/me', { method: 'PATCH', body: data }),
    uploadAvatar: (file) => { const form = new FormData(); form.append('avatar', file); return request('/me/avatar', { method: 'POST', body: form }); },
    feed: () => request('/feed'),
    recommendations: () => request('/recommendations'),
    suggestions: () => request('/users/suggestions'),
    lists: (params) => request('/lists', { query: params }),
    list: (id) => request('/lists/' + id),
    userLists: (handle) => request('/users/' + encodeURIComponent(handle.replace(/^@/, '')) + '/lists'),
    userFollowedLists: (handle) => request('/users/' + encodeURIComponent(handle.replace(/^@/, '')) + '/followed-lists'),
    followUser: (handle) => request('/users/' + encodeURIComponent(handle.replace(/^@/, '')) + '/follow', { method: 'PUT', body: {} }),
    unfollowUser: (handle) => request('/users/' + encodeURIComponent(handle.replace(/^@/, '')) + '/follow', { method: 'DELETE' }),
    likeReview: (id) => request('/reviews/' + id + '/like', { method: 'PUT', body: {} }),
    unlikeReview: (id) => request('/reviews/' + id + '/like', { method: 'DELETE' }),
    reviewComments: (id) => request('/reviews/' + id + '/comments'),
    reviewLikes: (id) => request('/reviews/' + id + '/likes'),
    commentReview: (id, body) => request('/reviews/' + id + '/comments', { method: 'POST', body: { body } }),
    createList: (data) => request('/lists', { method: 'POST', body: data }),
    updateList: (id, data) => request('/lists/' + id, { method: 'PATCH', body: data }),
    uploadListCover: (id, file) => { const form = new FormData(); form.append('cover', file); return request('/lists/' + id + '/cover', { method: 'POST', body: form }); },
    removeListCover: (id) => request('/lists/' + id + '/cover', { method: 'DELETE' }),
    deleteList: (id) => request('/lists/' + id, { method: 'DELETE' }),
    addListItem: (id, albumId, note) => request('/lists/' + id + '/items', { method: 'POST', body: { albumId, note } }),
    removeListItem: (id, itemId) => request('/lists/' + id + '/items/' + itemId, { method: 'DELETE' }),
    reorderList: (id, itemIds) => request('/lists/' + id + '/items/order', { method: 'PUT', body: { itemIds } }),
    listLikes: (id) => request('/lists/' + id + '/likes'),
    likeList: (id) => request('/lists/' + id + '/like', { method: 'PUT', body: {} }),
    unlikeList: (id) => request('/lists/' + id + '/like', { method: 'DELETE' }),
    followList: (id) => request('/lists/' + id + '/follow', { method: 'PUT', body: {} }),
    unfollowList: (id) => request('/lists/' + id + '/follow', { method: 'DELETE' }),
    stats: (year) => request('/me/stats', { query: { year } }),
    statsYears: () => request('/me/stats/years'),
    home: () => request('/home'),
    spotifySuggestions: () => request('/spotify/suggestions'),
    spotifyRecent: () => request('/spotify/recent'),
    disconnectSpotify: () => request('/spotify', { method: 'DELETE' }),

    // catálogo
    albums: (params) => request('/albums', { query: params }),          // {q, genre, sort, page, limit}
    search: (params) => request('/search', { query: params }),
    album: (id) => request('/albums/' + id),
    albumTracks: (id) => request('/albums/' + id + '/tracks'),
    albumRelated: (id) => request('/albums/' + id + '/related'),
    albumFriends: (id) => request('/albums/' + id + '/friends'),
    genres: () => request('/genres'),
    artists: (params) => request('/artists', { query: params }),
    artist: (id) => request('/artists/' + id),
    track: (id) => request('/tracks/' + id),
    trackReviews: (id, params) => request('/tracks/' + id + '/reviews', { query: params }),

    // notas e resenhas
    rateAlbum: (id, value) => request('/albums/' + id + '/rating', { method: 'PUT', body: { value } }),
    removeRating: (id) => request('/albums/' + id + '/rating', { method: 'DELETE' }),
    rateTrack: (id, value) => request('/tracks/' + id + '/rating', { method: 'PUT', body: { value } }),
    removeTrackRating: (id) => request('/tracks/' + id + '/rating', { method: 'DELETE' }),
    reviews: (albumId, params) => request('/albums/' + albumId + '/reviews', { query: params }),
    createReview: (albumId, body) => request('/albums/' + albumId + '/reviews', { method: 'POST', body: { body } }),
    createTrackReview: (trackId, body) => request('/tracks/' + trackId + '/reviews', { method: 'POST', body: { body } }),
    updateReview: (id, body) => request('/reviews/' + id, { method: 'PATCH', body: { body } }),
    deleteReview: (id) => request('/reviews/' + id, { method: 'DELETE' }),

    // favoritos e diário
    favorite: (albumId) => request('/albums/' + albumId + '/favorite', { method: 'PUT' }),
    unfavorite: (albumId) => request('/albums/' + albumId + '/favorite', { method: 'DELETE' }),
    favoriteTrack: (trackId) => request('/tracks/' + trackId + '/favorite', { method: 'PUT', body: {} }),
    unfavoriteTrack: (trackId) => request('/tracks/' + trackId + '/favorite', { method: 'DELETE' }),
    logListen: (albumId, listenedOn, note, rating) =>
      request('/diary', { method: 'POST', body: { albumId, listenedOn, note, rating } }),
    logTrackListen: (trackId, listenedOn, note) =>
      request('/diary', { method: 'POST', body: { trackId, listenedOn, note } }),
    deleteDiaryEntry: (id) => request('/diary/' + id, { method: 'DELETE' }),

    // perfis (handle sem o @)
    user: (handle) => request('/users/' + encodeURIComponent(handle.replace(/^@/, ''))),
    userPage: (handle) => request('/users/' + encodeURIComponent(handle.replace(/^@/, '')) + '/page'),
    userRatings: (handle, params) => request('/users/' + encodeURIComponent(handle.replace(/^@/, '')) + '/ratings', { query: params }),
    userDiary: (handle, params) => request('/users/' + encodeURIComponent(handle.replace(/^@/, '')) + '/diary', { query: params }),
    userReviews: (handle, params) => request('/users/' + encodeURIComponent(handle.replace(/^@/, '')) + '/reviews', { query: params }),
    userFavorites: (handle) => request('/users/' + encodeURIComponent(handle.replace(/^@/, '')) + '/favorites'),
    compatibility: (handle) => request('/users/' + encodeURIComponent(handle.replace(/^@/, '')) + '/compatibility'),
    notifications: () => request('/notifications'),
    markNotificationsRead: () => request('/notifications/read', { method: 'POST', body: {} }),
    userFollowers: (handle) => request('/users/' + encodeURIComponent(handle.replace(/^@/, '')) + '/followers'),
    userFollowing: (handle) => request('/users/' + encodeURIComponent(handle.replace(/^@/, '')) + '/following'),

    health: () => request('/health'),
  };

  global.Api = Api;
  global.ApiError = ApiError;
  global.Session = Session;
})(window);

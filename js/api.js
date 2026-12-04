/* ==========================================================================
   Jukeboxd — api.js
   Camada de comunicação com o back-end Phoenix (API JSON em /api).
   Carregue ANTES dos scripts de página:  <script src="js/api.js"></script>

   Endereço da API: por padrão http://localhost:4000/api. Para mudar, defina
   antes deste script:  <script>window.JUKEBOXD_API_BASE = 'https://meu-host/api'</script>
   ========================================================================== */
(function (global) {
  'use strict';

  const API_BASE = global.JUKEBOXD_API_BASE || '/api';
  let csrfToken = null;

  /* ---- sessão (token + usuário no localStorage) ------------------------- */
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

  /* ---- erro padronizado ------------------------------------------------- */
  class ApiError extends Error {
    constructor(status, payload) {
      const message = (payload && payload.error) || 'Algo deu errado. Tente novamente.';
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

    const headers = { Accept: 'application/json' };
    if (body !== undefined) headers['Content-Type'] = 'application/json';
    if (body !== undefined && !csrfToken) {
      const csrf = await fetch(API_BASE + '/csrf', { credentials: 'include', headers: { Accept: 'application/json' } });
      csrfToken = (await csrf.json()).csrfToken;
    }
    if (csrfToken && !['GET', 'HEAD'].includes(method)) headers['x-csrf-token'] = csrfToken;

    let response;
    try {
      response = await fetch(url, {
        method,
        headers,
        body: body !== undefined ? JSON.stringify(body) : undefined,
        credentials: 'include',
      });
    } catch (_) {
      throw new ApiError(0, { error: 'Não foi possível conectar ao servidor. A API está rodando?' });
    }

    if (response.status === 204) return null;

    let payload = null;
    try { payload = await response.json(); } catch (_) { /* corpo vazio */ }

    // token expirado/inválido: limpa a sessão para o front voltar ao estado de visitante
    if (response.status === 401) Session.clear();

    if (!response.ok) throw new ApiError(response.status, payload);
    return payload;
  }

  /* ---- endpoints ---------------------------------------------------------- */
  const Api = {
    // autenticação
    register: async (data) => { const response = await request('/auth/register', { method: 'POST', body: data }); Session.save(response.user); return response; },
    login: async (email, password) => { const response = await request('/auth/login', { method: 'POST', body: { email, password } }); Session.save(response.user); return response; },
    me: () => request('/auth/me'),
    logout: async () => { await request('/auth/logout', { method: 'DELETE', body: {} }); Session.clear(); },
    updateProfile: (data) => request('/me', { method: 'PATCH', body: data }),

    // catálogo
    albums: (params) => request('/albums', { query: params }),          // {q, genre, sort, page, limit}
    album: (id) => request('/albums/' + id),
    albumTracks: (id) => request('/albums/' + id + '/tracks'),
    albumRelated: (id) => request('/albums/' + id + '/related'),
    genres: () => request('/genres'),
    artists: (params) => request('/artists', { query: params }),
    artist: (id) => request('/artists/' + id),

    // notas e resenhas
    rateAlbum: (id, value) => request('/albums/' + id + '/rating', { method: 'PUT', body: { value } }),
    removeRating: (id) => request('/albums/' + id + '/rating', { method: 'DELETE' }),
    reviews: (albumId, params) => request('/albums/' + albumId + '/reviews', { query: params }),
    createReview: (albumId, body) => request('/albums/' + albumId + '/reviews', { method: 'POST', body: { body } }),
    updateReview: (id, body) => request('/reviews/' + id, { method: 'PATCH', body: { body } }),
    deleteReview: (id) => request('/reviews/' + id, { method: 'DELETE' }),

    // favoritos e diário
    favorite: (albumId) => request('/albums/' + albumId + '/favorite', { method: 'PUT' }),
    unfavorite: (albumId) => request('/albums/' + albumId + '/favorite', { method: 'DELETE' }),
    logListen: (albumId, listenedOn, note) =>
      request('/diary', { method: 'POST', body: { albumId, listenedOn, note } }),
    deleteDiaryEntry: (id) => request('/diary/' + id, { method: 'DELETE' }),

    // perfis (handle sem o @)
    user: (handle) => request('/users/' + handle),
    userDiary: (handle) => request('/users/' + handle + '/diary'),
    userReviews: (handle) => request('/users/' + handle + '/reviews'),
    userFavorites: (handle) => request('/users/' + handle + '/favorites'),

    health: () => request('/health'),
  };

  global.Api = Api;
  global.ApiError = ApiError;
  global.Session = Session;
})(window);

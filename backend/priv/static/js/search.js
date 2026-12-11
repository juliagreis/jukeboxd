/* Jukeboxd: busca integrada com catálogo persistido. */
document.addEventListener('DOMContentLoaded', () => {
  const resultsEl = document.getElementById('results');
  const input = document.getElementById('search-input');
  const form = document.getElementById('search-form');
  const tabs = document.querySelectorAll('.search-tabs button');
  const genreChipsEl = document.getElementById('genre-chips');
  const sortChipsEl = document.getElementById('sort-chips');
  const genreGroup = document.getElementById('genre-filter-group');
  const validTabs = ['albums', 'songs', 'artists', 'users', 'lists'];
  const state = { tab: validTabs.includes(qs('type')) ? qs('type') : 'albums', query: qs('q') || '', genre: qs('genre') || '', year: /^\d{4}$/.test(qs('year') || '') ? qs('year') : '', sort: 'relevance', page: 1 };
  if (state.query) input.value = state.query;
  const tablist = document.querySelector('.search-tabs[role="tablist"]');
  resultsEl.setAttribute('aria-live', 'polite');
  resultsEl.tabIndex = -1;
  let requestId = 0;
  let lastHtml = '';
  const importNote = document.createElement('p');
  importNote.className = 'result-row__meta';
  importNote.setAttribute('role', 'status');
  importNote.hidden = true;
  importNote.textContent = 'Procurando mais resultados…';
  resultsEl.before(importNote);

  const sortOptions = {
    albums: [['relevance', 'Relevância'], ['rating', 'Melhor avaliados'], ['year', 'Mais recentes']],
    songs: [['relevance', 'Título'], ['duration', 'Duração']],
    artists: [['relevance', 'Nome'], ['year', 'Mais recentes']],
    users: [['relevance', 'Nome'], ['recent', 'Novos perfis']],
    lists: [['relevance', 'Populares'], ['recent', 'Recentes'], ['title', 'Título']]
  };

  function updateFilters() {
    genreGroup.hidden = state.tab !== 'albums';
    const yearGroup = document.getElementById('year-filter-group');
    yearGroup.hidden = state.tab !== 'albums' || !state.year;
    document.getElementById('year-chips').innerHTML = `<button class="chip is-on" data-year type="button" aria-pressed="true" aria-label="Remover filtro do ano ${state.year}">Ano ${state.year}</button>`;
    const options = sortOptions[state.tab] || sortOptions.albums;
    if (!options.some(([value]) => value === state.sort)) state.sort = options[0][0];
    sortChipsEl.innerHTML = options.map(([value, label]) => `<button class="chip ${state.sort === value ? 'is-on' : ''}" data-sort="${value}" type="button" aria-pressed="${state.sort === value}">${label}</button>`).join('');
  }
  updateFilters();

  Api.genres().then(({ data }) => {
    genreChipsEl.innerHTML = data.map(g => `<button class="chip ${state.genre === g ? 'is-on' : ''}" data-genre="${escapeHTML(g)}" type="button" aria-pressed="${state.genre === g}">${escapeHTML(g)}</button>`).join('');
  }).catch(() => { genreChipsEl.innerHTML = '<span role="alert">Não foi possível carregar gêneros.</span>'; });

  const initialTab = [...tabs].find(button => button.dataset.tab === state.tab);
  setupTabs(tablist, { region: resultsEl, initial: initialTab, onChange: btn => {
    state.tab = btn.dataset.tab;
    state.page = 1;
    updateFilters();
    render();
  } });
  genreChipsEl.addEventListener('click', e => {
    const chip = e.target.closest('.chip'); if (!chip) return;
    state.genre = state.genre === chip.dataset.genre ? '' : chip.dataset.genre;
    state.page = 1;
    genreChipsEl.querySelectorAll('.chip').forEach(c => { const on = c.dataset.genre === state.genre; c.classList.toggle('is-on', on); c.setAttribute('aria-pressed', String(on)); });
    render();
  });
  document.getElementById('year-chips').addEventListener('click', () => { state.year = ''; state.page = 1; updateFilters(); render(); });
  sortChipsEl.addEventListener('click', (event) => {
    const chip = event.target.closest('[data-sort]');
    if (!chip) return;
    state.sort = chip.dataset.sort;
    state.page = 1;
    updateFilters();
    render();
  });
  form.addEventListener('submit', e => { e.preventDefault(); state.query = input.value.trim(); state.page = 1; render(); });

  function loadingHTML() {
    const what = state.query ? `Procurando “${escapeHTML(state.query)}”…` : 'Carregando…';
    return `<div class="search-loading"><p class="search-loading__text" role="status">${what}</p>${'<div class="search-loading__row" aria-hidden="true"><span></span><span><i></i><i></i></span></div>'.repeat(4)}</div>`;
  }

  // `retry` > 0 é uma nova tentativa silenciosa: mantém a lista na tela até chegar algo diferente.
  async function render(retry = 0) {
    const id = ++requestId;
    if (retry === 0) {
      importNote.hidden = true;
      lastHtml = '';
      resultsEl.innerHTML = loadingHTML();
    }
    try {
      const response = await Api.search({ q: state.query, type: state.tab, genre: state.tab === 'albums' ? state.genre : '', year: state.tab === 'albums' ? state.year : '', sort: state.sort, page: state.page, limit: 30 });
      if (id !== requestId) return;
      const values = response.data[state.tab] || [];
      const templates = {
        albums: a => `<a class="result-row is-album" href="album.html?id=${encodeURIComponent(a.id)}"><div class="cover"><img src="${escapeHTML(thumbCover(a.cover))}" alt="" width="56" height="56" loading="lazy" decoding="async">
        </div>
        <div>
          <div class="result-row__title">${escapeHTML(a.title)}</div>
          <div class="result-row__meta">${[a.artist, a.year, a.genre].filter(Boolean).map(escapeHTML).join(', ')} ${Number(a.ratingsCount ?? a.rating ?? 0) > 0 ? renderStars(Number(a.rating || 0)) : '<span class="result-row__none">sem notas</span>'}</div>
        </div></a>`,
        artists: a => `<a class="result-row" href="artist.html?id=${encodeURIComponent(a.id)}"><div class="cover"><img src="${escapeHTML(a.image)}" alt="" width="56" height="56" loading="lazy" decoding="async"></div><div><div class="result-row__title">${escapeHTML(a.name)}</div></div></a>`,
        songs: a => `<a class="result-row is-song" href="track.html?id=${encodeURIComponent(a.id)}"><div class="cover"><img src="${escapeHTML(thumbCover(a.album.cover))}" alt="" width="56" height="56" loading="lazy" decoding="async">
        </div>
        <div>
          <div class="result-row__title">${escapeHTML(a.title)}</div>
          <div class="result-row__meta">${escapeHTML(a.album.artist)}, ${escapeHTML(a.album.title)}, ${escapeHTML(a.len || '')}</div>
        </div></a>`,
        users: a => `<a class="result-row" href="profile.html?handle=${encodeURIComponent(a.handle)}">${avatarHTML(a, 56)}<div><div class="result-row__title">${escapeHTML(a.name)}</div><div class="result-row__meta">${escapeHTML(a.handle)}</div></div></a>`,
        lists: a => `<a class="result-row" href="list-detail.html?id=${encodeURIComponent(a.id)}"><div class="cover">${a.cover ? `<img src="${escapeHTML(thumbCover(a.cover))}" alt="" width="56" height="56" loading="lazy" decoding="async">` : `<span aria-hidden="true">${icon('music')}</span>`}</div>
        <div>
          <div class="result-row__title">${escapeHTML(a.title)}</div>
          <div class="result-row__meta">${plural(a.itemsCount || 0, 'álbum', 'álbuns')}, ${plural(a.likesCount || 0, 'curtida')}</div>
        </div></a>`
      };
      let html = values.map(templates[state.tab]).join('');
      const again = response.importing && retry < 10; // até ~25 s: o MusicBrainz no Render leva 10 a 20 s
      // sem nada ainda, mas a busca externa segue: continua carregando em vez de dizer que não achou
      if (!values.length && again) html = loadingHTML();
      else if (!values.length) {
        const labels = { albums: 'álbuns', songs: 'faixas', artists: 'artistas', users: 'usuários', lists: 'listas' };
        html = `<div class="card message-card">Nenhum resultado em ${labels[state.tab]}${state.query ? ` para “${escapeHTML(state.query)}”` : ''}.</div>`;
      }
      if (values.length || !again) html += `<nav class="search-pagination" aria-label="Paginação dos resultados"><button class="btn btn--ghost btn--sm" type="button" data-search-page="${state.page - 1}" ${state.page <= 1 ? 'disabled' : ''}>Anterior</button><span aria-live="polite">Página ${state.page}</span><button class="btn btn--ghost btn--sm" type="button" data-search-page="${state.page + 1}" ${response.hasMore ? '' : 'disabled'}>Próxima</button>
      </nav>`;
      const changed = html !== lastHtml;
      if (changed) resultsEl.innerHTML = html;
      lastHtml = html;
      importNote.hidden = !(again && values.length);
      if (again) setTimeout(() => { if (id === requestId) render(retry + 1); }, 2500);
      if (!changed) return;
      resultsEl.querySelectorAll('[data-search-page]').forEach((button) => button.addEventListener('click', () => {
        if (button.disabled) return;
        state.page = Number(button.dataset.searchPage);
        render();
        document.getElementById('main').scrollIntoView({ behavior: 'smooth' });
        resultsEl.focus({ preventScroll: true });
      }));
    } catch (error) {
      if (id === requestId) resultsEl.innerHTML = `<div class="card message-card" role="alert">${escapeHTML(error.message || 'Falha ao buscar.')} <button class="btn btn--ghost" id="retry-search">Tentar novamente</button></div>`;
      document.getElementById('retry-search')?.addEventListener('click', () => render());
    }
  }
  render();
});

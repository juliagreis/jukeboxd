/* Jukeboxd — busca integrada com catálogo persistido. */
document.addEventListener('DOMContentLoaded', () => {
  const resultsEl = document.getElementById('results');
  const input = document.getElementById('search-input');
  const form = document.getElementById('search-form');
  const tabs = document.querySelectorAll('.search-tabs button');
  const genreChipsEl = document.getElementById('genre-chips');
  const sortChips = document.querySelectorAll('.chip[data-sort]');
  const validTabs = ['albums', 'songs', 'artists', 'users', 'lists'];
  const state = { tab: validTabs.includes(qs('type')) ? qs('type') : 'albums', query: qs('q') || '', genre: '', sort: 'relevance' };
  if (state.query) input.value = state.query;
  tabs.forEach(button => {
    const active = button.dataset.tab === state.tab;
    button.classList.toggle('is-active', active);
    button.setAttribute('aria-selected', String(active));
  });
  let requestId = 0;

  Api.genres().then(({ data }) => {
    genreChipsEl.innerHTML = data.map(g => `<button class="chip" data-genre="${escapeHTML(g)}">${escapeHTML(g)}</button>`).join('');
  }).catch(() => { genreChipsEl.textContent = 'Não foi possível carregar gêneros.'; });

  tabs.forEach(btn => btn.addEventListener('click', () => {
    tabs.forEach(b => { b.classList.remove('is-active'); b.setAttribute('aria-selected', 'false'); });
    btn.classList.add('is-active'); btn.setAttribute('aria-selected', 'true');
    state.tab = btn.dataset.tab;
    render();
  }));
  genreChipsEl.addEventListener('click', e => {
    const chip = e.target.closest('.chip'); if (!chip) return;
    state.genre = state.genre === chip.dataset.genre ? '' : chip.dataset.genre;
    genreChipsEl.querySelectorAll('.chip').forEach(c => c.classList.toggle('is-on', c.dataset.genre === state.genre));
    render();
  });
  sortChips.forEach(chip => chip.addEventListener('click', () => {
    sortChips.forEach(c => c.classList.remove('is-on')); chip.classList.add('is-on'); state.sort = chip.dataset.sort; render();
  }));
  form.addEventListener('submit', e => { e.preventDefault(); state.query = input.value.trim(); render(); });

  async function render() {
    const id = ++requestId;
    resultsEl.innerHTML = '<p class="empty-state" role="status">Buscando…</p>';
    try {
      const { data } = await Api.search({ q: state.query, type: state.tab, genre: state.tab === 'albums' ? state.genre : '', sort: state.sort, limit: 50 });
      if (id !== requestId) return;
      const values = data[state.tab] || [];
      const templates = {
        albums: a => `<a class="result-row is-album" href="album.html?id=${encodeURIComponent(a.id)}"><div class="cover"><img src="${escapeHTML(a.cover)}" alt=""></div><div><div class="result-row__title">${escapeHTML(a.title)}</div><div class="result-row__meta">${escapeHTML(a.artist)} · ${a.year || '—'} · ${escapeHTML(a.genre || '')} · ${renderStars(Number(a.rating || 0))}</div></div><span class="pill">Álbum</span></a>`,
        artists: a => `<a class="result-row" href="artist.html?id=${encodeURIComponent(a.id)}"><div class="cover" style="border-radius:50%"><img src="${escapeHTML(a.image)}" alt=""></div><div><div class="result-row__title">${escapeHTML(a.name)}</div></div><span class="pill">Artista</span></a>`,
        songs: a => `<a class="result-row is-song" href="track.html?id=${encodeURIComponent(a.id)}"><div class="cover"><img src="${escapeHTML(a.album.cover)}" alt=""></div><div><div class="result-row__title">${escapeHTML(a.title)}</div><div class="result-row__meta">${escapeHTML(a.album.artist)} · ${escapeHTML(a.album.title)} · ${escapeHTML(a.len || '')}</div></div><span class="pill">Faixa</span></a>`,
        users: a => `<a class="result-row" href="profile.html?handle=${encodeURIComponent(a.handle)}"><div class="cover" style="border-radius:50%"><img src="${escapeHTML(a.avatar)}" alt=""></div><div><div class="result-row__title">${escapeHTML(a.name)}</div><div class="result-row__meta">${escapeHTML(a.handle)}</div></div><span class="pill">Pessoa</span></a>`,
        lists: a => `<a class="result-row" href="list-detail.html?id=${encodeURIComponent(a.id)}"><div class="cover"><span>♫</span></div><div><div class="result-row__title">${escapeHTML(a.title)}</div><div class="result-row__meta">${Number(a.itemsCount || 0)} álbuns · ${Number(a.likesCount || 0)} curtidas</div></div><span class="pill">Lista</span></a>`
      };
      resultsEl.innerHTML = values.map(templates[state.tab]).join('');
      if (!values.length) {
        const labels = { albums: 'álbuns', songs: 'faixas', artists: 'artistas', users: 'usuários', lists: 'listas' };
        resultsEl.innerHTML = `<div class="card" style="padding:40px;text-align:center;color:var(--text-muted)">Nenhum resultado em ${labels[state.tab]}${state.query ? ` para “${escapeHTML(state.query)}”` : ''}.</div>`;
      }
    } catch (error) {
      if (id === requestId) resultsEl.innerHTML = `<div class="card" role="alert" style="padding:32px;text-align:center">${escapeHTML(error.message || 'Falha ao buscar.')} <button class="btn btn--ghost" id="retry-search">Tentar novamente</button></div>`;
      document.getElementById('retry-search')?.addEventListener('click', render);
    }
  }
  render();
});

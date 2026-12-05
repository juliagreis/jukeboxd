/* Estatísticas pessoais servidas pela API. */
document.addEventListener('DOMContentLoaded', async () => {
  const grid = document.getElementById('stat-grid');
  await (window.JukeboxdSessionReady || Promise.resolve(null));
  if (!Session.isLoggedIn) { grid.innerHTML = '<p>Entre para ver suas estatísticas pessoais. <a href="login.html?next=stats.html">Entrar</a></p>'; return; }
  const monthNames = ['Jan', 'Fev', 'Mar', 'Abr', 'Mai', 'Jun', 'Jul', 'Ago', 'Set', 'Out', 'Nov', 'Dez'];
  let year = new Date().getFullYear();
  let currentStats = null;
  async function load() {
    grid.innerHTML = '<p role="status">Carregando estatísticas…</p>';
    try {
      const [{ data: s }, { data: years }] = await Promise.all([Api.stats(year), Api.statsYears()]);
      currentStats = s;
      const switcher = document.getElementById('year-switch');
      switcher.innerHTML = years.map(y => `<button class="${Number(y) === Number(year) ? 'is-active' : ''}" data-year="${Number(y)}">${Number(y)}</button>`).join('');
      switcher.querySelectorAll('button').forEach(btn => btn.addEventListener('click', () => { year = Number(btn.dataset.year); load(); }));
      grid.innerHTML = `<div class="card stat-card"><div class="stat-card__value">${Number(s.listens || 0).toLocaleString('pt-BR')}</div><div class="stat-card__label">escutas registradas</div></div><div class="card stat-card"><div class="stat-card__value">${Number(s.albums || 0)}</div><div class="stat-card__label">álbuns diferentes</div></div><div class="card stat-card"><div class="stat-card__value">${Number(s.artists || 0)}</div><div class="stat-card__label">artistas diferentes</div></div><div class="card stat-card"><div class="stat-card__value">${Number(s.averageRating || 0).toFixed(1)}</div><div class="stat-card__label">nota média no ano</div></div>`;
      const monthly = s.listensByMonth || [];
      const max = Math.max(...monthly.map(m => Number(m.count || 0)), 1);
      document.getElementById('bars').innerHTML = monthly.map(m => `<div class="bar" style="height:${(Number(m.count || 0) / max) * 100}%" title="${monthNames[m.month - 1]}: ${m.count}"><span>${monthNames[m.month - 1]}</span></div>`).join('');
      document.getElementById('genre-bars').innerHTML = (s.topGenres || []).map(g => `<div style="margin-bottom:14px"><div style="display:flex;justify-content:space-between;font-size:.85rem;margin-bottom:6px"><span>${escapeHTML(g.name)}</span><span style="color:var(--text-muted)">${Number(g.pct || 0)}%</span></div><div style="height:8px;border-radius:999px;background:var(--bg-alt);overflow:hidden"><div style="height:100%;width:${Math.max(0, Math.min(100, Number(g.pct || 0)))}%;background:linear-gradient(90deg,var(--amber-dim),var(--amber));border-radius:999px"></div></div></div>`).join('') || '<p>Sem dados de gênero neste ano.</p>';
      document.getElementById('top-albums').innerHTML = (s.topAlbums || []).map((a, i) => `<a class="rank-row" href="album.html?id=${encodeURIComponent(a.id)}"><span class="rank">${i + 1}</span><span class="cover"><img src="${escapeHTML(a.cover || '')}" alt=""></span><span>${escapeHTML(a.title)}<br><span style="color:var(--text-muted);font-size:.78rem">${escapeHTML(a.artist)} · ${a.listens} escutas</span></span></a>`).join('') || '<p>Sem escutas registradas neste ano.</p>';
      document.getElementById('top-artists').innerHTML = (s.topArtists || []).map((a, i) => `<a class="rank-row" href="search.html?q=${encodeURIComponent(a.name)}&type=artists"><span class="rank">${i + 1}</span><span class="cover" style="border-radius:50%"><img src="${escapeHTML(a.image || '')}" alt=""></span><span>${escapeHTML(a.name)}<br><span style="color:var(--text-muted);font-size:.78rem">${a.albums} álbuns · ${a.listens} escutas</span></span></a>`).join('') || '<p>Sem artistas neste ano.</p>';
      document.getElementById('top-rated').innerHTML = (s.topRated || []).map((a, i) => `<a class="rank-row" href="album.html?id=${encodeURIComponent(a.id)}"><span class="rank">${i + 1}</span><span class="cover"><img src="${escapeHTML(a.cover || '')}" alt=""></span><span>${escapeHTML(a.title)}<br>${renderStars(Number(a.rating || 0))}</span></a>`).join('') || '<p>Você ainda não avaliou álbuns neste ano.</p>';
    } catch (error) { grid.innerHTML = `<p role="alert">${escapeHTML(error.message || 'Não foi possível carregar as estatísticas.')}</p><button class="btn btn--ghost" id="retry-stats">Tentar novamente</button>`; document.getElementById('retry-stats')?.addEventListener('click', load); }
  }
  await load();
  document.getElementById('export-btn').addEventListener('click', () => {
    if (!currentStats) return;
    const rows = [['Jukeboxd — retrospecto', currentStats.year], ['Escutas', currentStats.listens], ['Álbuns diferentes', currentStats.albums], ['Artistas diferentes', currentStats.artists], ['Nota média', currentStats.averageRating], ['Mês', 'Escutas'], ...(currentStats.listensByMonth || []).map(m => [monthNames[m.month - 1], m.count]), ['Gênero', 'Percentual'], ...(currentStats.topGenres || []).map(g => [g.name, `${g.pct}%`]), ['Álbum mais ouvido', 'Escutas'], ...(currentStats.topAlbums || []).map(a => [a.title, a.listens]), ['Artista mais ouvido', 'Escutas'], ...(currentStats.topArtists || []).map(a => [a.name, a.listens]), ['Melhor avaliado', 'Nota'], ...(currentStats.topRated || []).map(a => [a.title, a.rating])];
    const csv = '\uFEFF' + rows.map(row => row.map(value => `"${String(value ?? '').replaceAll('"', '""')}"`).join(';')).join('\r\n');
    const url = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8' }));
    const link = document.createElement('a'); link.href = url; link.download = `jukeboxd-retrospecto-${year}.csv`; link.click(); URL.revokeObjectURL(url);
  });
});

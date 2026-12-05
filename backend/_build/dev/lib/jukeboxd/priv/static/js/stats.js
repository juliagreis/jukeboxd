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
      const shareButton = document.getElementById('share-image-btn');
      shareButton.disabled = false;
      shareButton.textContent = 'Baixar imagem da retrospectiva';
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

  document.getElementById('share-image-btn').addEventListener('click', async (event) => {
    if (!currentStats) return;
    const button = event.currentTarget;
    button.disabled = true;
    try {
      const blob = await createRecapImage(currentStats, monthNames);
      const fileName = `jukeboxd-retrospecto-${currentStats.year}.png`;
      if (navigator.canShare && navigator.share && typeof File !== 'undefined') {
        const file = new File([blob], fileName, { type: 'image/png' });
        if (navigator.canShare({ files: [file] })) {
          await navigator.share({ title: `Meu ano musical de ${currentStats.year}`, files: [file] });
          return;
        }
      }
      const url = URL.createObjectURL(blob);
      const link = document.createElement('a');
      link.href = url;
      link.download = fileName;
      link.click();
      setTimeout(() => URL.revokeObjectURL(url), 1000);
    } catch (error) {
      if (error.name !== 'AbortError') showToast('Não foi possível gerar a imagem da retrospectiva.');
    } finally {
      button.disabled = false;
    }
  });
});

function createRecapImage(stats, monthNames) {
  const canvas = document.createElement('canvas');
  canvas.width = 1200;
  canvas.height = 1500;
  const context = canvas.getContext('2d');
  if (!context) return Promise.reject(new Error('Canvas indisponível'));

  const gradient = context.createLinearGradient(0, 0, 1200, 1500);
  gradient.addColorStop(0, '#201b18');
  gradient.addColorStop(1, '#080807');
  context.fillStyle = gradient;
  context.fillRect(0, 0, canvas.width, canvas.height);

  context.fillStyle = '#e9a83b';
  context.beginPath();
  context.arc(1020, 170, 92, 0, Math.PI * 2);
  context.fill();
  context.strokeStyle = 'rgba(255,255,255,.08)';
  context.lineWidth = 3;
  for (const radius of [42, 64, 86]) {
    context.beginPath();
    context.arc(1020, 170, radius, 0, Math.PI * 2);
    context.stroke();
  }
  context.fillStyle = '#201b18';
  context.beginPath();
  context.arc(1020, 170, 12, 0, Math.PI * 2);
  context.fill();

  context.fillStyle = '#e9a83b';
  context.font = '700 28px Arial, sans-serif';
  context.fillText('JUKEBOXD  /  RETROSPECTIVA', 80, 100);
  context.fillStyle = '#fffaf2';
  context.font = '700 100px Arial, sans-serif';
  context.fillText(String(stats.year), 76, 250);
  context.fillStyle = '#c9bfb3';
  context.font = '32px Arial, sans-serif';
  context.fillText('Meu ano em música', 82, 310);

  const metrics = [
    [Number(stats.listens || 0).toLocaleString('pt-BR'), 'ESCUTAS'],
    [String(stats.albums || 0), 'ÁLBUNS'],
    [String(stats.artists || 0), 'ARTISTAS'],
    [Number(stats.averageRating || 0).toFixed(1), 'NOTA MÉDIA']
  ];
  metrics.forEach(([value, label], index) => {
    const x = 82 + (index % 2) * 520;
    const y = 430 + Math.floor(index / 2) * 190;
    context.fillStyle = '#28231e';
    roundRect(context, x, y, 480, 145, 22);
    context.fill();
    context.fillStyle = '#fffaf2';
    context.font = '700 58px Arial, sans-serif';
    context.fillText(value, x + 28, y + 68);
    context.fillStyle = '#c9bfb3';
    context.font = '700 20px Arial, sans-serif';
    context.fillText(label, x + 30, y + 112);
  });

  const genres = (stats.topGenres || []).slice(0, 3);
  context.fillStyle = '#e9a83b';
  context.font = '700 22px Arial, sans-serif';
  context.fillText('GÊNEROS QUE MARCARAM O ANO', 82, 860);
  context.fillStyle = '#fffaf2';
  context.font = '34px Arial, sans-serif';
  context.fillText(genres.length ? genres.map((genre) => genre.name).join('  ·  ') : 'Novas descobertas pela frente', 82, 915, 1030);

  const topAlbum = (stats.topAlbums || [])[0];
  const topArtist = (stats.topArtists || [])[0];
  context.fillStyle = '#e9a83b';
  context.font = '700 22px Arial, sans-serif';
  context.fillText('MAIS OUVIDO', 82, 1035);
  context.fillText('ARTISTA EM DESTAQUE', 630, 1035);
  context.fillStyle = '#fffaf2';
  context.font = '700 32px Arial, sans-serif';
  wrapCanvasText(context, topAlbum ? topAlbum.title : 'Ainda por descobrir', 82, 1090, 460, 42, 2);
  wrapCanvasText(context, topArtist ? topArtist.name : 'Ainda por descobrir', 630, 1090, 470, 42, 2);
  if (topAlbum) {
    context.fillStyle = '#c9bfb3';
    context.font = '24px Arial, sans-serif';
    context.fillText(`${topAlbum.listens} escutas`, 82, 1180);
  }

  const monthly = stats.listensByMonth || [];
  const max = Math.max(...monthly.map((month) => Number(month.count || 0)), 1);
  const chartX = 82;
  const chartY = 1300;
  const barWidth = 58;
  const gap = 24;
  context.fillStyle = '#c9bfb3';
  context.font = '18px Arial, sans-serif';
  monthly.slice(0, 12).forEach((month, index) => {
    const x = chartX + index * (barWidth + gap);
    const height = Math.max(5, (Number(month.count || 0) / max) * 100);
    context.fillStyle = '#e9a83b';
    roundRect(context, x, chartY - height, barWidth, height, 8);
    context.fill();
    context.fillStyle = '#c9bfb3';
    context.fillText(monthNames[month.month - 1] || '', x + 3, chartY + 30);
  });
  context.fillStyle = '#8f8579';
  context.font = '18px Arial, sans-serif';
  context.fillText('jukeboxd · seu gosto, sua história', 82, 1435);

  return new Promise((resolve, reject) => canvas.toBlob((blob) => blob ? resolve(blob) : reject(new Error('Falha ao exportar PNG')), 'image/png'));
}

function roundRect(context, x, y, width, height, radius) {
  context.beginPath();
  context.roundRect(x, y, width, height, radius);
}

function wrapCanvasText(context, text, x, y, maxWidth, lineHeight, maxLines) {
  const words = String(text).split(/\s+/);
  let line = '';
  let lineNumber = 0;
  for (const word of words) {
    const candidate = line ? `${line} ${word}` : word;
    if (context.measureText(candidate).width > maxWidth && line) {
      context.fillText(line, x, y + lineNumber * lineHeight, maxWidth);
      line = word;
      lineNumber += 1;
      if (lineNumber >= maxLines) break;
    } else {
      line = candidate;
    }
  }
  if (line && lineNumber < maxLines) context.fillText(line, x, y + lineNumber * lineHeight, maxWidth);
}

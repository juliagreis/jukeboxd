/* Estatísticas pessoais servidas por /api/me/stats (totais, nota média, série mensal,
   gêneros, rankings e melhores notas), exportação CSV e imagem PNG da retrospectiva. */
document.addEventListener('DOMContentLoaded', async () => {
  const grid = document.getElementById('stat-grid');
  const exportButton = document.getElementById('export-btn');
  const imageButton = document.getElementById('share-image-btn');
  const switcher = document.getElementById('year-switch');
  const monthNames = ['Jan', 'Fev', 'Mar', 'Abr', 'Mai', 'Jun', 'Jul', 'Ago', 'Set', 'Out', 'Nov', 'Dez'];
  const IMAGE_LABEL = 'Baixar imagem da retrospectiva';
  const EXPORT_LABEL = 'Baixar retrospecto anual (CSV)';

  grid.setAttribute('aria-live', 'polite');
  switcher.setAttribute('role', 'group');
  switcher.setAttribute('aria-label', 'Ano das estatísticas');

  await (window.JukeboxdSessionReady || Promise.resolve(null));
  if (!Session.isLoggedIn) {
    lockPage(grid.closest('.container'), 'stats.html', 'Entre para ver quanto você ouviu, seus gêneros e artistas mais ouvidos.', '.stats-head');
    switcher.hidden = true;
    exportButton.disabled = true;
    imageButton.disabled = true;
    imageButton.textContent = IMAGE_LABEL;
    return;
  }

  let year = new Date().getFullYear();
  let currentStats = null;
  let requestId = 0;
  const hasData = stats => Number(stats.listens || 0) > 0 || (stats.topRated || []).length > 0;
  const emptyNote = text => `<p class="empty-state">${escapeHTML(text)}</p>`;

  function renderYears(years, focusYear) {
    switcher.innerHTML = years.map(y => `<button type="button" class="${Number(y) === Number(year) ? 'is-active' : ''}" data-year="${Number(y)}" aria-pressed="${Number(y) === Number(year)}">${Number(y)}</button>`).join('');
    switcher.querySelectorAll('button').forEach(btn => btn.addEventListener('click', () => { year = Number(btn.dataset.year); load(year); }));
    if (focusYear) switcher.querySelector(`[data-year="${focusYear}"]`)?.focus();
  }

  async function load(focusYear) {
    const id = ++requestId;
    currentStats = null;
    exportButton.disabled = true;
    imageButton.disabled = true;
    imageButton.textContent = 'Preparando imagem…';
    grid.setAttribute('aria-busy', 'true');
    grid.innerHTML = '<p role="status">Carregando estatísticas…</p>';
    try {
      const [{ data: s }, { data: years }] = await Promise.all([Api.stats(year), Api.statsYears()]);
      if (id !== requestId) return;
      currentStats = s;
      renderYears(years, focusYear);
      const has = hasData(s);
      exportButton.disabled = !has;
      imageButton.disabled = !has;
      imageButton.textContent = has ? IMAGE_LABEL : 'Sem dados para gerar a imagem';
      exportButton.textContent = EXPORT_LABEL;

      grid.innerHTML = `${has ? '' : `<p class="empty-state" style="grid-column:1/-1">Você ainda não registrou escutas nem avaliações em ${Number(year)}. Registre escutas nas páginas de álbum e faixa para ver sua retrospectiva.</p>`}<div class="card stat-card"><div class="stat-card__value">${Number(s.listens || 0).toLocaleString('pt-BR')}</div><div class="stat-card__label">${Number(s.listens) === 1 ? 'escuta registrada' : 'escutas registradas'}</div></div><div class="card stat-card"><div class="stat-card__value">${Number(s.albums || 0)}</div><div class="stat-card__label">${Number(s.albums) === 1 ? 'álbum diferente' : 'álbuns diferentes'}</div></div><div class="card stat-card"><div class="stat-card__value">${Number(s.artists || 0)}</div><div class="stat-card__label">${Number(s.artists) === 1 ? 'artista diferente' : 'artistas diferentes'}</div></div><div class="card stat-card"><div class="stat-card__value">${Number(s.averageRating || 0).toFixed(1).replace('.', ',')}</div><div class="stat-card__label">nota média no ano</div></div>`;

      const monthly = s.listensByMonth || [];
      const max = Math.max(...monthly.map(m => Number(m.count || 0)), 1);
      const bars = document.getElementById('bars');
      bars.setAttribute('role', 'img');
      bars.setAttribute('aria-label', has ? `Escutas por mês em ${year}: ${monthly.map(m => `${monthNames[m.month - 1]} ${m.count}`).join(', ')}.` : `Nenhuma escuta registrada em ${year}.`);
      bars.innerHTML = monthly.map(m => `<div class="bar" style="height:${(Number(m.count || 0) / max) * 100}%" title="${monthNames[m.month - 1]}: ${Number(m.count || 0)}"><span>${monthNames[m.month - 1]}</span></div>`).join('');
      document.getElementById('genre-bars').innerHTML = (s.topGenres || []).map(g => `<div style="margin-bottom:14px"><div style="display:flex;justify-content:space-between;font-size:.85rem;margin-bottom:6px"><span>${escapeHTML(g.name)}</span><span style="color:var(--text-muted)">${Number(g.pct || 0)}%</span></div><div aria-hidden="true" style="height:8px;border-radius:999px;background:var(--bg-alt);overflow:hidden"><div style="height:100%;width:${Math.max(0, Math.min(100, Number(g.pct || 0)))}%;background:linear-gradient(90deg,var(--amber-dim),var(--amber));border-radius:999px"></div></div></div>`).join('') || emptyNote(`Sem dados de gênero em ${year}.`);
      document.getElementById('top-albums').innerHTML = (s.topAlbums || []).map((a, i) => `<a class="rank-row" href="album.html?id=${encodeURIComponent(a.id)}"><span class="rank">${i + 1}</span><span class="cover"><img src="${escapeHTML(a.cover || '')}" alt=""></span><span>${escapeHTML(a.title)}<br><span style="color:var(--text-muted);font-size:.78rem">${escapeHTML(a.artist)}, ${plural(a.listens, 'escuta')}</span></span></a>`).join('') || emptyNote(`Sem escutas registradas em ${year}.`);
      document.getElementById('top-artists').innerHTML = (s.topArtists || []).map((a, i) => `<a class="rank-row" href="search.html?q=${encodeURIComponent(a.name)}&type=artists"><span class="rank">${i + 1}</span><span class="cover" style="border-radius:50%"><img src="${escapeHTML(a.image || '')}" alt=""></span><span>${escapeHTML(a.name)}<br><span style="color:var(--text-muted);font-size:.78rem">${plural(a.albums, 'álbum', 'álbuns')}, ${plural(a.listens, 'escuta')}</span></span></a>`).join('') || emptyNote(`Sem artistas em ${year}.`);
      document.getElementById('top-rated').innerHTML = (s.topRated || []).map((a, i) => `<a class="rank-row" href="album.html?id=${encodeURIComponent(a.id)}"><span class="rank">${i + 1}</span><span class="cover"><img src="${escapeHTML(a.cover || '')}" alt=""></span><span>${escapeHTML(a.title)}<br>${renderStars(Number(a.rating || 0))}</span></a>`).join('') || emptyNote(`Você ainda não avaliou álbuns em ${year}.`);
    } catch (error) {
      if (id !== requestId) return;
      imageButton.textContent = 'Imagem indisponível';
      grid.innerHTML = `<p role="alert">${escapeHTML(errorMessage(error, 'Não foi possível carregar as estatísticas.'))} <button class="btn btn--ghost btn--sm" id="retry-stats" type="button">Tentar novamente</button></p>`;
      document.getElementById('retry-stats')?.addEventListener('click', () => load());
    } finally { if (id === requestId) grid.removeAttribute('aria-busy'); }
  }
  await load();

  /* ---- CSV ------------------------------------------------------------------ */
  // Células de texto que começam com = + - @ viram fórmulas no Excel; o apóstrofo evita isso.
  const csvCell = value => {
    let text = String(value ?? '');
    if (typeof value === 'string' && /^[=+\-@\t\r]/.test(text)) text = `'${text}`;
    return `"${text.replaceAll('"', '""')}"`;
  };
  function download(blob, fileName) {
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = fileName;
    document.body.appendChild(link);
    link.click();
    link.remove();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }

  exportButton.addEventListener('click', () => {
    if (!currentStats) return;
    try {
      const s = currentStats;
      const rows = [['Retrospecto Jukeboxd', s.year], ['Escutas', s.listens], ['Álbuns diferentes', s.albums], ['Artistas diferentes', s.artists], ['Nota média', s.averageRating], ['Mês', 'Escutas'], ...(s.listensByMonth || []).map(m => [monthNames[m.month - 1], m.count]), ['Gênero', 'Percentual'], ...(s.topGenres || []).map(g => [g.name, `${g.pct}%`]), ['Álbum mais ouvido', 'Escutas'], ...(s.topAlbums || []).map(a => [a.title, a.listens]), ['Artista mais ouvido', 'Escutas'], ...(s.topArtists || []).map(a => [a.name, a.listens]), ['Melhor avaliado', 'Nota'], ...(s.topRated || []).map(a => [a.title, a.rating])];
      const csv = '﻿' + rows.map(row => row.map(csvCell).join(';')).join('\r\n');
      download(new Blob([csv], { type: 'text/csv;charset=utf-8' }), `jukeboxd-retrospecto-${s.year}.csv`);
      showToast('CSV da retrospectiva gerado.');
    } catch (error) { showToast('Não foi possível gerar o CSV.', 'error'); }
  });

  /* ---- imagem PNG (gerada no navegador; compartilha quando o navegador permite) -- */
  imageButton.addEventListener('click', async () => {
    if (!currentStats) return;
    setBusy(imageButton, true, 'Gerando imagem…');
    try {
      const blob = await createRecapImage(currentStats, monthNames);
      const fileName = `jukeboxd-retrospecto-${currentStats.year}.png`;
      // compartilhar só em tela de toque (celular); no computador o botão baixa o arquivo
      if (matchMedia('(pointer: coarse)').matches && navigator.canShare && navigator.share && typeof File !== 'undefined') {
        const file = new File([blob], fileName, { type: 'image/png' });
        if (navigator.canShare({ files: [file] })) {
          await navigator.share({ title: `Meu ano musical de ${currentStats.year}`, files: [file] });
          return;
        }
      }
      download(blob, fileName);
      showToast('Imagem da retrospectiva gerada.');
    } catch (error) {
      if (error.name !== 'AbortError') showToast('Não foi possível gerar a imagem da retrospectiva.', 'error');
    } finally {
      setBusy(imageButton, false);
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
  context.fillText('Retrospectiva Jukeboxd', 80, 100);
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
  context.fillText('Gêneros mais ouvidos', 82, 860);
  context.fillStyle = '#fffaf2';
  context.font = '34px Arial, sans-serif';
  context.fillText(genres.length ? genres.map((genre) => genre.name).join(', ') : 'Nenhum gênero registrado', 82, 915, 1030);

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
    context.fillText(`${plural(topAlbum.listens, 'escuta')}`, 82, 1180);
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
  context.fillText('jukeboxd', 82, 1435);

  return new Promise((resolve, reject) => canvas.toBlob((blob) => blob ? resolve(blob) : reject(new Error('Falha ao exportar PNG')), 'image/png'));
}

function roundRect(context, x, y, width, height, radius) {
  context.beginPath();
  if (typeof context.roundRect === 'function') { context.roundRect(x, y, width, height, radius); return; }
  // Navegadores sem CanvasRenderingContext2D.roundRect (Chrome < 99, Safari < 16).
  const r = Math.min(radius, width / 2, height / 2);
  context.moveTo(x + r, y);
  context.arcTo(x + width, y, x + width, y + height, r);
  context.arcTo(x + width, y + height, x, y + height, r);
  context.arcTo(x, y + height, x, y, r);
  context.arcTo(x, y, x + width, y, r);
  context.closePath();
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

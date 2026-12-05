/* Detalhe de faixa; favorita e escuta são persistidas no banco. */
document.addEventListener('DOMContentLoaded', async () => {
  await (window.JukeboxdSessionReady || Promise.resolve(null));
  const head = document.getElementById('track-head');
  const id = qs('id');
  if (!id) { head.textContent = 'Faixa não informada.'; return; }
  try {
    const { data: track } = await Api.track(id);
    document.getElementById('page-title')?.replaceChildren(document.createTextNode(`${track.title} — Jukeboxd`));
    document.title = `${track.title} — Jukeboxd`;
    head.innerHTML = `<div class="detail-head__cover"><img src="${escapeHTML(track.album.cover)}" alt="Capa de ${escapeHTML(track.album.title)}"></div><div><p class="detail-head__kind">Faixa ${track.position || ''}</p><h1>${escapeHTML(track.title)}</h1><p class="detail-head__artist"><a href="album.html?id=${encodeURIComponent(track.albumId)}">${escapeHTML(track.album.title)}</a> · <a href="artist.html?id=${encodeURIComponent(track.album.artistId)}">${escapeHTML(track.album.artist)}</a></p><div class="detail-head__meta"><span class="pill">${escapeHTML(track.length || 'Duração indisponível')}</span><span class="pill">${escapeHTML(track.album.year || '')}</span></div><div class="detail-head__actions">${Session.isLoggedIn ? '<button class="btn btn--ghost" id="favorite-track" type="button"></button><button class="btn btn--primary" id="log-track" type="button">Registrar escuta</button>' : '<a class="btn btn--primary" href="login.html">Entre para registrar esta faixa</a>'}</div></div>`;
    document.getElementById('track-album').innerHTML = albumTileHTML(track.album);
    if (Session.isLoggedIn) {
      const button = document.getElementById('favorite-track');
      let favorite = Boolean(track.favorited);
      const paint = () => { button.textContent = favorite ? '♥ Favoritada' : '♡ Favoritar'; button.classList.toggle('btn--primary', favorite); button.classList.toggle('btn--ghost', !favorite); };
      paint();
      button.addEventListener('click', async () => {
        button.disabled = true;
        try { favorite ? await Api.unfavoriteTrack(track.id) : await Api.favoriteTrack(track.id); favorite = !favorite; paint(); }
        catch (error) { showToast(error.message); }
        finally { button.disabled = false; }
      });
      document.getElementById('log-track').addEventListener('click', async () => {
        const note = prompt('Nota opcional sobre esta escuta:') || '';
        try { await Api.logTrackListen(track.id, new Date().toISOString().slice(0, 10), note); showToast('Faixa registrada no seu diário.'); }
        catch (error) { showToast(error.message); }
      });
    }
  } catch (error) {
    head.innerHTML = `<p role="alert">${escapeHTML(error.message || 'Não foi possível carregar a faixa.')}</p><a href="search.html?type=songs">Voltar à busca de faixas</a>`;
  }
});

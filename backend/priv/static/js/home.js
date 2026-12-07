/* Jukeboxd — início, usando o catálogo persistido do Phoenix. */
document.addEventListener('DOMContentLoaded', async () => {
  await (window.JukeboxdSessionReady || Promise.resolve(null));
  const feedEl = document.getElementById('feed-list');
  const popularEl = document.getElementById('popular-list');
  const followEl = document.getElementById('follow-list');
  const recEl = document.getElementById('rec-grid');
  const newEl = document.getElementById('new-grid');
  const sleeveEl = document.getElementById('hero-sleeve');
  const discLabelEl = document.getElementById('hero-disc-label');
  const empty = (target, message) => { target.innerHTML = `<li class="empty-state">${escapeHTML(message)}</li>`; };

  try {
    const current = Session.user;
    const [{ data: albums }, { data: suggestions }, { data: newest }, recommendations, profileRes] = await Promise.all([
      Api.albums({ limit: 30, sort: 'weekly' }), Api.suggestions(), Api.albums({ limit: 6, sort: 'year' }),
      current ? Api.recommendations() : Promise.resolve({ data: [] }),
      current ? Api.user(current.handle).catch(() => ({ data: null })) : Promise.resolve({ data: null })
    ]);
    const showcase = profileRes.data?.showcase;
    if (discLabelEl && showcase?.label) {
      discLabelEl.textContent = showcase.label;
    }
    if (sleeveEl) {
      const latestAlbum = showcase?.album || albums.find(a => a.ratingsCount > 0) || albums[0];
      if (latestAlbum) {
        const title = latestAlbum.title || 'Álbum em destaque';
        const cover = latestAlbum.cover || 'images/cover-placeholder.svg';
        sleeveEl.innerHTML = `<a href="album.html?id=${encodeURIComponent(latestAlbum.id)}" title="${escapeHTML(title)}" style="display:block;width:100%;height:100%"><img src="${escapeHTML(cover)}" alt="${escapeHTML('Capa de ' + title)}" onerror="this.onerror=null;this.src='images/cover-placeholder.svg'"></a>`;
      }
    }
    const popular = albums.slice(0, 4);
    popularEl.innerHTML = popular.map(a => `<li><a class="cover" href="album.html?id=${encodeURIComponent(a.id)}" style="width:42px;height:42px"><img src="${escapeHTML(a.cover)}" alt=""></a><div class="who">${escapeHTML(a.title)}<span>${escapeHTML(a.artist)}</span></div></li>`).join('');
    recEl.innerHTML = current
      ? (recommendations.data.map(albumTileHTML).join('') || '<p class="empty-state">Registre escutas para personalizar suas recomendações.</p>')
      : '<p class="empty-state">Entre para receber recomendações com base no que você ouve.</p>';
    newEl.innerHTML = newest.map(albumTileHTML).join('') || '<p class="empty-state">Ainda não há lançamentos no catálogo.</p>';

    followEl.innerHTML = suggestions.filter(u => !current || u.id !== current.id).map(u => `<li><a class="cover" href="profile.html?handle=${encodeURIComponent(u.handle)}" style="width:42px;height:42px;border-radius:50%"><img src="${escapeHTML(u.avatar)}" alt=""></a><div class="who">${escapeHTML(u.name)}<span>${escapeHTML(u.handle)}</span></div></li>`).join('');
    if (!followEl.innerHTML) empty(followEl, 'Entre para receber sugestões de pessoas.');

    if (current) {
      const { data: activities } = await Api.feed();
      feedEl.innerHTML = activities.map(a => {
        const actor = a.actor || {};
        const meta = a.metadata || {};
        const albumHref = meta.trackId ? `track.html?id=${encodeURIComponent(meta.trackId)}` : meta.albumId ? `album.html?id=${encodeURIComponent(meta.albumId)}` : 'search.html';
        const verb = a.verb === 'reviewed' ? 'escreveu uma resenha sobre' : a.verb === 'rated' ? 'avaliou' : a.verb === 'favorited' ? 'favoritou' : a.verb === 'logged' ? 'registrou uma escuta de' : a.verb === 'created_list' ? 'criou uma lista' : 'teve uma atividade';
        const item = a.targetType === 'list' ? `a lista <a href="list-detail.html?id=${encodeURIComponent(a.targetId)}">${escapeHTML(meta.title || 'lista')}</a>` : `<a href="${albumHref}">${escapeHTML(meta.title || (meta.trackId ? 'uma faixa' : 'um álbum'))}</a>`;
        const when = a.insertedAt ? new Date(a.insertedAt).toLocaleString('pt-BR') : '';
        return `<li class="feed-item"><div class="feed-item__cover"><a href="profile.html?handle=${encodeURIComponent(actor.handle || '')}"><img src="${escapeHTML(actor.avatar || '')}" alt="${escapeHTML(actor.name || 'Usuário')}"></a></div><div><div class="feed-item__head"><strong>${escapeHTML(actor.name || 'Usuário')}</strong> ${verb} ${item}</div><div class="feed-item__meta"><span>${escapeHTML(when)}</span></div></div></li>`;
      }).join('');
      if (!activities.length) empty(feedEl, 'Ainda não há atividade de pessoas que você segue.');
    } else {
      empty(feedEl, 'Entre para acompanhar a atividade de pessoas que você segue.');
    }
  } catch (error) {
    [feedEl, popularEl, followEl, recEl, newEl].forEach(el => { el.innerHTML = `<p class="empty-state">${escapeHTML(error.message || 'Não foi possível carregar esta seção.')}</p>`; });
  }
});

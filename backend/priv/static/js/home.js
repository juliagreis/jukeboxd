/* Jukeboxd: início, usando o catálogo persistido do Phoenix. */

const FALLBACK_COVER = 'images/cover-placeholder.svg';
const timeHTML = iso => iso ? `<time datetime="${escapeHTML(iso)}" title="${escapeHTML(new Date(iso).toLocaleString('pt-BR', { dateStyle: 'full', timeStyle: 'short' }))}">${escapeHTML(relativeTime(iso))}</time>` : '';
const coverHTML = meta => `<a class="cover" href="album.html?id=${encodeURIComponent(meta.albumId || '')}" title="${escapeHTML(meta.title || '')}"><img src="${escapeHTML(encodeURI(meta.cover || FALLBACK_COVER))}" alt="Capa de ${escapeHTML(meta.title || 'álbum')}" loading="lazy" onerror="this.onerror=null;this.src='${FALLBACK_COVER}'"></a>`;
const excerpt = text => { const t = String(text || '').trim(); return t.length > 200 ? t.slice(0, 200).trimEnd() + '…' : t; };

/* notas seguidas da mesma pessoa viram um único item com as capas lado a lado */
function groupFeed(activities) {
  const out = [];
  for (const a of activities) {
    const last = out[out.length - 1];
    const isRate = a.verb === 'rated' && a.targetType === 'album';
    if (isRate && last?.group && last.actor?.id === a.actor?.id) last.group.push(a);
    else out.push(isRate ? { ...a, group: [a] } : a);
  }
  return out;
}

function feedItemHTML(a, loggedIn = true) {
  const actor = a.actor || {};
  const meta = a.metadata || {};
  const who = userLink(actor);
  const avatar = `<div class="feed-item__cover"><a href="${profileHref(actor)}" aria-label="Perfil de ${escapeHTML(actor.name || 'Usuário')}">${avatarHTML(actor, 48)}</a></div>`;
  const wrap = (head, body, extra = '') => `<li class="feed-item">${avatar}<div><div class="feed-item__head">${head}</div>${body}<div class="feed-item__meta">${timeHTML(a.insertedAt)}${extra}</div></div></li>`;
  if (a.group?.length > 1) {
    return wrap(`${who} avaliou ${plural(a.group.length, 'álbum', 'álbuns')}`, `<div class="feed-item__covers">${a.group.map(g => coverHTML(g.metadata || {})).join('')}</div>`);
  }
  const link = `<a href="${meta.trackId ? `track.html?id=${encodeURIComponent(meta.trackId)}` : `album.html?id=${encodeURIComponent(meta.albumId || '')}`}">${escapeHTML(meta.title)}</a>`;
  if (a.targetType === 'list') return wrap(`${who} criou a lista <a href="list-detail.html?id=${encodeURIComponent(a.targetId)}">${escapeHTML(meta.title)}</a>`, '');
  const stars = meta.rating ? renderStars(Number(meta.rating)) : '';
  if (a.verb === 'rated' || a.verb === 'reviewed') {
    const review = a.verb === 'reviewed' ? a.review : null;
    const target = `album.html?id=${encodeURIComponent(meta.albumId || '')}${review ? `#review-${encodeURIComponent(review.id)}` : ''}`;
    const body = `<div class="feed-item__album">${coverHTML(meta)}<div>${meta.trackId ? stars : `<a class="feed-item__stars" href="${target}" aria-label="${review ? 'Ler a resenha' : 'Ver o álbum'}">${stars}</a>`}${review && meta.excerpt ? `<p class="feed-item__quote">${escapeHTML(excerpt(meta.excerpt))}</p>` : ''}</div></div>`;
    const actions = review && loggedIn ? `<button class="btn btn--ghost btn--sm" type="button" data-like-review="${escapeHTML(review.id)}" aria-pressed="${Boolean(review.liked)}" aria-label="Curtir resenha de ${escapeHTML(actor.name || 'Usuário')}: ${plural(review.likesCount || 0, 'curtida')}"><span aria-hidden="true">${icon('heart', { filled: review.liked })}</span> Curtir</button>${likersButtonHTML('review', review.id, review.likesCount)}<button class="btn btn--ghost btn--sm" type="button" data-toggle-comments="${escapeHTML(review.id)}" aria-expanded="false"><span>Comentar (<span data-comment-count>${Number(review.commentsCount || 0)}</span>)</span></button>` : '';
    return wrap(`${who} ${review ? 'escreveu uma resenha sobre' : 'avaliou'} ${link}`, body + (review ? `<div data-comments-for="${escapeHTML(review.id)}" hidden></div>` : ''), actions);
  }
  const verb = a.verb === 'favorited' ? 'favoritou' : a.verb === 'logged' ? 'registrou uma escuta de' : 'teve uma atividade em';
  return wrap(`${who} ${verb} ${link}`, '');
}

async function onFeedClick(event) {
  const like = event.target.closest('[data-like-review]');
  const toggle = event.target.closest('[data-toggle-comments]');
  if (like) {
    const liked = like.getAttribute('aria-pressed') === 'true';
    like.disabled = true;
    try {
      const { data } = liked ? await Api.unlikeReview(like.dataset.likeReview) : await Api.likeReview(like.dataset.likeReview);
      like.setAttribute('aria-pressed', String(data.liked));
      like.setAttribute('aria-label', like.getAttribute('aria-label').replace(/: .*$/, `: ${plural(data.likesCount, 'curtida')}`));
      like.firstElementChild.innerHTML = icon('heart', { filled: data.liked });
      updateLikersButton(like, 'review', like.dataset.likeReview, data.likesCount);
    } catch (error) { showToast(errorMessage(error), 'error'); }
    finally { like.disabled = false; }
  } else if (toggle) {
    const panel = toggle.closest('li').querySelector('[data-comments-for]');
    const open = toggle.getAttribute('aria-expanded') !== 'true';
    toggle.setAttribute('aria-expanded', String(open));
    panel.hidden = !open;
    if (open) await renderComments(panel, toggle.dataset.toggleComments, { loggedIn: true, onCount: n => { toggle.querySelector('[data-comment-count]').textContent = n; } });
  }
}

function renderLastDisc(rated) {
  document.getElementById('last-disc-heading').textContent = rated ? 'Seu último disco' : 'Avalie seu primeiro álbum';
  document.getElementById('last-disc-body').innerHTML = rated
    ? `<div class="last-disc__card">${coverHTML({ albumId: rated.id, title: rated.title, cover: rated.cover })}<div><h2><a href="album.html?id=${encodeURIComponent(rated.id)}">${escapeHTML(rated.title)}</a></h2><p>${artistLink(rated.artist, rated.artistId)}</p>${renderStars(Number(rated.userRating))}<p>Nota de ${escapeHTML(new Date(rated.ratedAt).toLocaleDateString('pt-BR'))}</p></div></div>`
    : '<p class="empty-state">Dê sua primeira nota para ela aparecer aqui. <a href="search.html">Buscar álbuns</a></p>';
}
const hasCover = a => a.cover && !/placeholder/.test(a.cover);

/* hero do visitante: uma resenha real recente; sem ela, o álbum mais ouvido da semana */
function renderHero(activities, albums) {
  const sleeveEl = document.getElementById('hero-sleeve');
  const captionEl = document.getElementById('hero-caption');
  if (!sleeveEl || !captionEl) return;
  const proof = activities.find(a => a.verb === 'reviewed' && a.metadata?.albumId && a.metadata?.excerpt);
  const top = albums.find(hasCover) || albums[0];
  const meta = proof ? proof.metadata : top ? { albumId: top.id, title: top.title, cover: top.cover } : null;
  if (!meta) return;
  const href = `album.html?id=${encodeURIComponent(meta.albumId)}`;
  sleeveEl.innerHTML = `<a href="${href}" title="${escapeHTML(meta.title)}" class="hero__sleeve-link"><img src="${escapeHTML(encodeURI(meta.cover || FALLBACK_COVER))}" alt="Capa de ${escapeHTML(meta.title)}" onerror="this.onerror=null;this.src='${FALLBACK_COVER}'"></a>`;
  captionEl.innerHTML = proof
    ? `<span class="hero__caption-label">Resenha recente</span><a href="${href}"><strong>${escapeHTML(proof.actor?.name || 'Alguém')}</strong> deu ${escapeHTML(plural(Number(meta.rating) || 0, 'estrela'))} para <strong>${escapeHTML(meta.title)}</strong></a><q>${escapeHTML(excerpt(meta.excerpt).slice(0, 110))}</q>`
    : `<span class="hero__caption-label">Mais ouvido esta semana</span><a href="${href}"><strong>${escapeHTML(meta.title)}</strong>${top?.artist ? ` de ${escapeHTML(top.artist)}` : ''}</a>`;
}

/* "Do seu Spotify": só aparece se a pessoa conectou; qualquer falha esconde a seção */
async function renderSpotify() {
  try {
    const status = await Api.spotifyStatus();
    if (!status.available || !status.connected) return;
    const { toRate = [], fromTopArtists = [] } = await Api.spotifySuggestions();
    // fora do catálogo: manda para a busca, que importa do MusicBrainz
    const items = [...toRate, ...fromTopArtists].filter(hasCover).slice(0, 6);
    document.getElementById('spotify-row').innerHTML = items.map(a => `<a href="${a.id ? `album.html?id=${encodeURIComponent(a.id)}` : `search.html?q=${encodeURIComponent(a.searchQuery)}`}" title="${escapeHTML(a.title)}"><img src="${escapeHTML(encodeURI(a.cover))}" alt="Capa de ${escapeHTML(a.title)}" loading="lazy"><span>${escapeHTML(a.title)}</span></a>`).join('');
    document.getElementById('spotify-section').hidden = !items.length;
  } catch { /* sem Spotify a home segue normal */ }
}

document.addEventListener('DOMContentLoaded', async () => {
  await (window.JukeboxdSessionReady || Promise.resolve(null));
  if (Session.user) renderSpotify();
  const feedEl = document.getElementById('feed-list');
  const popularEl = document.getElementById('popular-list');
  const followEl = document.getElementById('follow-list');
  const recEl = document.getElementById('rec-grid');
  const newEl = document.getElementById('new-grid');
  const empty = (target, message) => { target.innerHTML = `<li class="empty-state">${escapeHTML(message)}</li>`; };
  const inviteHTML = '<li class="feed-invite"><a href="register.html">Entre</a> para seguir pessoas e acompanhar o que elas ouvem.</li>';

  try {
    const current = Session.user;
    // visitante: o feed público pode não existir no back; sem ele, só o convite
    const [{ data: albums }, { data: suggestions }, { data: newest }, recommendations, lastRatingRes, feedRes] = await Promise.all([
      Api.albums({ limit: 30, sort: 'weekly' }), Api.suggestions(), Api.albums({ limit: 24, sort: 'year' }),
      current ? Api.recommendations() : Api.albums({ limit: 6, sort: 'rating' }),
      current ? Api.userRatings(current.handle, { limit: 1 }).catch(() => ({ data: [] })) : Promise.resolve({ data: [] }),
      Api.feed().catch(error => (current ? Promise.reject(error) : { data: [] }))
    ]);
    const activities = feedRes.data || [];
    if (current) renderLastDisc(lastRatingRes.data[0]);
    else renderHero(activities, albums);

    popularEl.innerHTML = albums.slice(0, 4).map(a => `<li><a class="cover" href="album.html?id=${encodeURIComponent(a.id)}" style="width:42px;height:42px"><img src="${escapeHTML(a.cover)}" alt=""></a><div class="who"><a href="album.html?id=${encodeURIComponent(a.id)}">${escapeHTML(a.title)}</a><span>${artistLink(a.artist, a.artistId)}</span></div></li>`).join('');
    if (current) {
      recEl.innerHTML = recommendations.data.map(albumTileHTML).join('') || '<p class="empty-state">Registre escutas para personalizar suas recomendações.</p>';
    } else {
      document.getElementById('rec-heading').textContent = 'Mais bem avaliados';
      recEl.innerHTML = recommendations.data.map(albumTileHTML).join('') || '<p class="empty-state">Ainda não há álbuns avaliados.</p>';
    }
    const seen = new Set();
    const releases = newest.filter(a => {
      const key = `${a.title}|${a.artist}`.toLowerCase();
      if (!hasCover(a) || seen.has(key)) return false;
      seen.add(key);
      return true;
    }).slice(0, 6);
    newEl.innerHTML = releases.map(albumTileHTML).join('') || '<p class="empty-state">Ainda não há lançamentos no catálogo.</p>';

    followEl.innerHTML = suggestions.filter(u => !current || u.id !== current.id).map(u => `<li><a href="${profileHref(u)}" aria-label="Perfil de ${escapeHTML(u.name)}">${avatarHTML(u, 42)}</a><div class="who">${userLink(u, escapeHTML(u.name))}<span>${escapeHTML(u.handle)}</span></div>${current ? `<button class="btn btn--ghost btn--sm" type="button" data-follow="${escapeHTML(u.handle)}" aria-pressed="false">Seguir</button>` : ''}</li>`).join('');
    if (!followEl.innerHTML) empty(followEl, current ? 'Você já segue todo mundo por aqui.' : 'Ainda não há pessoas para sugerir.');
    followEl.addEventListener('click', async event => {
      const button = event.target.closest('[data-follow]');
      if (!button) return;
      const following = button.getAttribute('aria-pressed') === 'true';
      button.disabled = true;
      try {
        await (following ? Api.unfollowUser(button.dataset.follow) : Api.followUser(button.dataset.follow));
        button.setAttribute('aria-pressed', String(!following));
        button.textContent = following ? 'Seguir' : 'Seguindo';
      } catch (error) { showToast(errorMessage(error), 'error'); }
      finally { button.disabled = false; }
    });

    if (current) {
      document.getElementById('feed-heading').textContent = 'Novidades de quem você segue';
      // 15 novidades por vez; "Ver mais" mostra as próximas 15
      const items = groupFeed(activities);
      let shown = 0;
      const more = document.createElement('button');
      more.type = 'button';
      more.className = 'btn btn--ghost feed-more';
      more.textContent = 'Ver mais';
      const showMore = () => {
        feedEl.insertAdjacentHTML('beforeend', items.slice(shown, shown + 15).map(a => feedItemHTML(a, true)).join(''));
        shown += 15;
        more.hidden = shown >= items.length;
      };
      feedEl.innerHTML = '';
      showMore();
      feedEl.after(more);
      more.addEventListener('click', showMore);
      if (!activities.length) empty(feedEl, 'Ainda não há atividade de pessoas que você segue.');
      feedEl.addEventListener('click', onFeedClick);
    } else {
      feedEl.innerHTML = groupFeed(activities).slice(0, 6).map(a => feedItemHTML(a, false)).join('') + inviteHTML;
    }
  } catch (error) {
    [feedEl, popularEl, followEl, recEl, newEl].forEach(el => { el.innerHTML = `<p class="empty-state">${escapeHTML(error.message || 'Não foi possível carregar esta seção.')}</p>`; });
  }
});

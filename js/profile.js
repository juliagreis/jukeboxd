/* Perfis públicos e próprio perfil com dados reais da API (diário, resenhas de álbuns e
   faixas, favoritos, listas, seguidores/seguindo, edição de perfil e avatar). */
document.addEventListener('DOMContentLoaded', async () => {
  const AVATAR_TYPES = ['image/png', 'image/jpeg', 'image/webp'];
  const AVATAR_MAX_BYTES = 2_000_000; // mesmo limite do servidor (AvatarStorage)
  const head = document.getElementById('profile-head');
  const params = new URLSearchParams(location.search);
  await (window.JukeboxdSessionReady || Promise.resolve(null));
  const me = Session.user;
  // volta da autorização do Spotify: avisa e limpa o parâmetro da URL
  const spotifyResult = params.get('spotify');
  if (spotifyResult) {
    showToast(spotifyResult === 'conectado' ? 'Spotify conectado.' : 'Não foi possível conectar o Spotify.', spotifyResult === 'conectado' ? undefined : 'error');
    params.delete('spotify');
    history.replaceState(null, '', location.pathname + (params.size ? `?${params}` : '') + location.hash);
  }
  const handle = params.get('handle') || (params.get('id') ? '' : me?.handle);
  if (!handle) {
    if (me) {
      head.innerHTML = '<p role="alert">Perfil não encontrado. <a href="index.html">Volte ao início</a>.</p>';
    } else {
      head.innerHTML = loginGateHTML('profile.html', 'Entre para ver seu perfil, sua estante e quem você segue.');
      document.querySelectorAll('.tabs, [role="tabpanel"]').forEach(el => { el.hidden = true; });
    }
    return;
  }
  setupTabs(document.querySelector('.tabs[role="tablist"]'));
  head.innerHTML = '<p role="status">Carregando perfil…</p>';

  // Cada lista falha sozinha: um erro em "diário" não esconde o resto do perfil.
  const settle = promise => promise.then(value => ({ ok: true, value }), error => ({ ok: false, error }));

  try {
    const { data: user } = await Api.user(handle);
    const [ratingsRes, diary, reviews, favorites, lists, followedLists, followers, following] = await Promise.all([
      settle(Api.userRatings(handle)), settle(Api.userDiary(handle)), settle(Api.userReviews(handle)),
      settle(Api.userFavorites(handle)), settle(Api.userLists(handle)), settle(Api.userFollowedLists(handle)), settle(Api.userFollowers(handle)),
      settle(Api.userFollowing(handle)),
    ]);
    const rows = result => (result.ok ? result.value.data : []);
    const isMe = Boolean(me && me.id === user.id);
    document.getElementById('page-title').textContent = `${user.name} no Jukeboxd`;
    document.title = `${user.name} no Jukeboxd`;
    const counts = user.counts || {};
    const followersTotal = counts.followers ?? rows(followers).length;

    head.innerHTML = `<div class="profile-head__avatar" id="profile-avatar" role="img" aria-label="Foto de perfil de ${escapeHTML(user.name)}">${avatarHTML(user, 104)}</div>
      <div><h1>${escapeHTML(user.name)}</h1><p class="profile-head__handle">${escapeHTML(user.handle)}, no Jukeboxd desde ${escapeHTML(user.joined || '')}</p>${user.bio ? `<p class="profile-head__bio">${escapeHTML(user.bio)}</p>` : ''}
        <ul class="profile-head__stats" aria-label="Resumo do perfil"><li id="ratings-stat"><strong>…</strong> avaliações</li><li>${countHTML(counts.diary ?? rows(diary).length, 'escuta')}</li><li>${countHTML(rows(lists).length, 'lista')}</li><li><button class="stat-btn" type="button" id="open-followers" data-count="${followersTotal}">${countHTML(followersTotal, 'seguidor')}</button></li><li><button class="stat-btn" type="button" id="open-following" data-count="${counts.following ?? rows(following).length}">${countHTML(counts.following ?? rows(following).length, 'seguindo', 'seguindo')}</button></li></ul></div>
      <div class="profile-head__actions">${isMe
        ? '<button class="btn btn--ghost" id="edit-profile" type="button">Editar perfil</button> <button class="btn btn--ghost" id="avatar-btn" type="button">Trocar avatar</button><input id="avatar-upload" type="file" accept="image/png,image/jpeg,image/webp" hidden aria-label="Escolher imagem de avatar"> <a class="btn btn--ghost" href="stats.html">Ver estatísticas</a> <a class="btn btn--ghost btn--sm" id="spotify-connect" href="/api/spotify/connect" hidden>Conectar Spotify</a><p class="field__error" id="avatar-error" role="alert"></p><p class="field__hint" id="avatar-hint" hidden>PNG, JPEG ou WebP, até 2 MB.</p>'
        : me ? `<button class="btn ${user.following ? 'btn--ghost' : 'btn--primary'}" id="follow-btn" type="button" aria-pressed="${Boolean(user.following)}">${user.following ? 'Seguindo' : 'Seguir'}</button>`
          : `<a class="btn btn--primary" href="login.html?next=${encodeURIComponent('profile.html?handle=' + user.handle.replace(/^@/, ''))}">Entrar para seguir</a>`}</div>`;

    const showcase = user.showcase || { mode: user.showcaseMode || 'latest_rated', label: 'último avaliado', album: null };
    const showcaseEl = document.createElement('section');
    showcaseEl.className = 'profile-showcase';
    showcaseEl.setAttribute('aria-label', 'Destaque musical do perfil');
    const scAlbum = showcase.album;
    const scCover = scAlbum?.cover || 'images/cover-placeholder.svg';
    const scSleeve = scAlbum
      ? `<a href="album.html?id=${encodeURIComponent(scAlbum.id)}" title="${escapeHTML(scAlbum.title)}" style="display:block;width:100%;height:100%"><img src="${escapeHTML(scCover)}" alt="${escapeHTML('Capa de ' + scAlbum.title)}" onerror="this.onerror=null;this.src='images/cover-placeholder.svg'"></a>`
      : `<img src="images/cover-placeholder.svg" alt="Sem álbum em destaque">`;
    const scInfo = scAlbum
      ? `<span class="profile-showcase__tag">${escapeHTML(showcase.label)}</span><div class="profile-showcase__title"><a href="album.html?id=${encodeURIComponent(scAlbum.id)}">${escapeHTML(scAlbum.title)}</a></div><p class="profile-showcase__artist">${artistLink(scAlbum.artist, scAlbum.artistId)}${scAlbum.year ? `, ${escapeHTML(scAlbum.year)}` : ''}</p>`
      : `<span class="profile-showcase__tag">${escapeHTML(showcase.label)}</span><p class="profile-showcase__empty">Nenhum álbum nesta categoria ainda.</p>`;
    showcaseEl.innerHTML = `<div class="hero__disc profile-showcase__disc"><div class="disc"><div class="disc-label">${escapeHTML(showcase.label)}</div></div><div class="hero__sleeve">${scSleeve}</div></div><div class="profile-showcase__info">${scInfo}</div>`;

    // Com o modo padrão (último avaliado) a Estante já mostra isso; o bloco só aparece com outro destaque.
    if (showcase.mode !== 'latest_rated') head.insertAdjacentElement('afterend', showcaseEl);

    /* ---- compatibilidade (só no perfil de outra pessoa, logado) ------------ */
    if (me && !isMe) {
      Api.compatibility(handle).then(({ data }) => {
        const box = document.createElement('section');
        box.className = 'profile-compat';
        box.setAttribute('aria-label', 'Compatibilidade musical');
        box.innerHTML = data.score == null
          ? '<p>Poucos álbuns em comum para comparar.</p>'
          : `<p><strong>Compatibilidade: ${Number(data.score)}%</strong> <span>${plural(data.common, 'álbum em comum', 'álbuns em comum')}</span></p>${data.shared?.length ? `<div class="profile-compat__covers">${data.shared.slice(0, 6).map(coverLink).join('')}</div>` : ''}`;
        (showcaseEl.isConnected ? showcaseEl : head).insertAdjacentElement('afterend', box);
      }).catch(() => {});
    }

    /* ---- seguidores / seguindo no diálogo de pessoas (main.js) ---------------- */
    const openPeople = (opener, title, result) => openPeopleDialog(title, () => (result.ok ? Promise.resolve(result.value) : Promise.reject(result.error)), {
      opener,
      onToggle: person => {
        if (person.id === user.id) setFollowing(person.following);
        if (isMe) setCount('open-following', Math.max(0, Number(document.getElementById('open-following').dataset.count) + (person.following ? 1 : -1)), 'seguindo', 'seguindo');
      },
    });
    document.getElementById('open-followers').addEventListener('click', e => openPeople(e.currentTarget, 'Seguidores', followers));
    document.getElementById('open-following').addEventListener('click', e => openPeople(e.currentTarget, 'Seguindo', following));

    /* ---- estante ---------------------------------------------------------- */
    const ratedTotal = await setupShelf(handle, ratingsRes);
    document.getElementById('ratings-stat').innerHTML = ratedTotal == null ? '<strong>–</strong> avaliações' : countHTML(ratedTotal, 'avaliação', 'avaliações');

    const renderDiary = d => {
      const href = d.trackId ? `track.html?id=${encodeURIComponent(d.trackId)}` : `album.html?id=${encodeURIComponent(d.albumId)}`;
      return `<a class="diary-row" href="${href}"><time datetime="${escapeHTML(d.date)}">${new Date(`${d.date}T12:00:00`).toLocaleDateString('pt-BR')}</time><span class="cover"><img src="${escapeHTML(d.album.cover)}" alt=""></span><span>${escapeHTML(d.track?.title || d.album.title)} <span style="color:var(--text-muted)">de ${escapeHTML(d.album.artist)}${d.track ? `, ${escapeHTML(d.album.title)}` : ''}</span></span>${d.rating ? renderStars(Number(d.rating)) : ''}</a>`;
    };
    fillPanel('diary-panel', diary, 'Nenhuma escuta registrada.', 'diário', renderDiary, page => Api.userDiary(handle, { page }));
    const renderReview = r => {
      const isTrack = Boolean(r.trackId);
      const title = isTrack ? r.track.title : r.album.title;
      const href = isTrack ? `track.html?id=${encodeURIComponent(r.trackId)}` : `album.html?id=${encodeURIComponent(r.albumId)}`;
      const cover = (r.album || r.track?.album)?.cover;
      return `<article class="review review--card">${cover ? `<a class="review__cover" href="${href}" tabindex="-1" aria-hidden="true"><img src="${escapeHTML(cover)}" alt="" loading="lazy"></a>` : ''}<div><div class="review__head"><strong>${escapeHTML(title)}</strong><span class="pill">${isTrack ? 'Faixa' : 'Álbum'}</span>${r.rating ? renderStars(Number(r.rating)) : ''}<time datetime="${escapeHTML(r.date)}">${new Date(r.date).toLocaleDateString('pt-BR')}</time></div><p class="review__body">${escapeHTML(r.body)}</p><a href="${href}">Ver ${isTrack ? 'faixa' : 'álbum'}<span class="sr-only"> ${escapeHTML(title)}</span></a></div></article>`;
    };
    fillPanel('reviews-panel', reviews, 'Nenhuma resenha publicada.', 'resenhas', renderReview, page => Api.userReviews(handle, { page }));
    fillPanel('favorites-panel', favorites, 'Nenhum álbum favoritado.', 'favoritos', albumTileHTML);
    fillPanel('lists-panel', lists, 'Nenhuma lista criada.', 'listas', listCardHTML);
    if (followedLists.ok && followedLists.value.data.length) {
      const section = document.createElement('section');
      section.className = 'followed-lists';
      section.innerHTML = `<h3>Listas que segue</h3><div class="grid-lists">${followedLists.value.data.map(listCardHTML).join('')}</div>`;
      document.getElementById('lists-panel').parentElement.append(section);
    }
    if (isMe) {
      const listsPanel = document.getElementById('lists-panel');
      const bar = document.createElement('div');
      bar.className = 'panel-actions';
      bar.innerHTML = `<button class="btn btn--primary btn--sm" type="button">Nova lista</button>`;
      bar.querySelector('button').addEventListener('click', openNewListDialog);
      listsPanel.before(bar);
    }

    /* ---- seguir -------------------------------------------------------- */
    function setFollowing(value) {
      user.following = value;
      counts.followers = Number(counts.followers ?? followersTotal) + (value ? 1 : -1);
      setCount('open-followers', counts.followers, 'seguidor');
      const button = document.getElementById('follow-btn');
      if (!button) return;
      button.textContent = value ? 'Seguindo' : 'Seguir';
      button.setAttribute('aria-pressed', String(value));
      button.classList.toggle('btn--primary', !value);
      button.classList.toggle('btn--ghost', value);
    }
    document.getElementById('follow-btn')?.addEventListener('click', async event => {
      const button = event.currentTarget;
      button.disabled = true;
      try {
        if (user.following) await Api.unfollowUser(user.handle); else await Api.followUser(user.handle);
        setFollowing(!user.following);
        showToast(user.following ? `Você segue ${user.name}.` : `Você deixou de seguir ${user.name}.`);
      } catch (error) { showToast(errorMessage(error), 'error'); } finally { button.disabled = false; }
    });

    if (isMe) renderSpotifyBox();

    /* ---- editar perfil (diálogo com erro por campo) ------------------------ */
    document.getElementById('edit-profile')?.addEventListener('click', async () => {
      const saved = await openDialog({
        title: 'Editar perfil',
        submitLabel: 'Salvar alterações',
        fields: [
          { name: 'name', label: 'Nome', value: user.name, required: true, min: 2, max: 60, autocomplete: 'name', requiredMessage: 'Digite seu nome.' },
          { name: 'handle', label: 'Nome de usuário', value: user.handle.replace(/^@/, ''), required: true, hint: '3 a 20 letras, números, "." ou "_" (sem @).', test: v => /^@?[a-zA-Z0-9_.]{3,20}$/.test(v), message: 'Use de 3 a 20 letras, números, "." ou "_".', requiredMessage: 'Escolha um nome de usuário.' },
          { name: 'bio', label: 'Bio', type: 'textarea', value: user.bio || '', max: 300, hint: 'Até 300 caracteres.' },
          {
            name: 'showcaseMode',
            label: 'Destaque no disco',
            type: 'select',
            value: user.showcaseMode || 'latest_rated',
            hint: 'Define qual álbum aparece no disco do seu perfil e da página inicial.',
            options: [
              ['latest_rated', 'Último avaliado'],
              ['top_rated', 'Melhor avaliado'],
              ['current_album', 'Álbum do momento'],
              ['favorite', 'Favorito'],
              ['most_listened', 'Mais ouvido']
            ]
          },
        ],
        onSubmit: values => Api.updateProfile({ name: values.name, handle: values.handle.replace(/^@/, ''), bio: values.bio, showcaseMode: values.showcaseMode }),
      });
      if (!saved) return;
      showToast('Perfil atualizado.');
      const newHandle = saved.data?.handle?.replace(/^@/, '');
      location.href = newHandle && params.get('handle') ? `profile.html?handle=${encodeURIComponent(newHandle)}` : location.pathname;
    });

    /* ---- avatar: valida tipo/tamanho antes de enviar -------------------------- */
    const avatarInput = document.getElementById('avatar-upload');
    const avatarError = document.getElementById('avatar-error');
    const avatarButton = document.getElementById('avatar-btn');
    avatarButton?.addEventListener('click', () => { document.getElementById('avatar-hint').hidden = false; avatarInput.click(); });
    avatarInput?.addEventListener('change', async () => {
      const file = avatarInput.files?.[0];
      avatarInput.value = ''; // permite escolher o mesmo arquivo de novo depois de um erro
      avatarError.textContent = '';
      if (!file) return;
      const problem = !AVATAR_TYPES.includes(file.type) ? 'Formato não aceito. Envie uma imagem PNG, JPEG ou WebP.'
        : file.size > AVATAR_MAX_BYTES ? `A imagem tem ${(file.size / 1_000_000).toFixed(1).replace('.', ',')} MB; o máximo é 2 MB.`
          : file.size === 0 ? 'O arquivo está vazio.' : '';
      if (problem) { avatarError.textContent = problem; avatarButton.focus(); return; }
      setBusy(avatarButton, true, 'Enviando…');
      try {
        const { data } = await Api.uploadAvatar(file);
        document.getElementById('profile-avatar').innerHTML = avatarHTML({ ...user, avatar: data.avatar }, 104);
        document.querySelectorAll('[data-current-user-initial]').forEach(el => { el.innerHTML = avatarHTML({ ...user, avatar: data.avatar }, 34); });
        showToast('Avatar atualizado.');
      } catch (error) {
        avatarError.textContent = error.errors?.avatar?.join(' ') || (error.status === 413 ? 'A imagem deve ter no máximo 2 MB.' : errorMessage(error, 'Não foi possível enviar a imagem.'));
      } finally { setBusy(avatarButton, false); avatarButton.focus(); }
    });
  } catch (error) {
    head.innerHTML = `<p role="alert">${escapeHTML(error.status === 404 ? 'Perfil não encontrado.' : errorMessage(error, 'Não foi possível carregar o perfil.'))}</p><p><a href="index.html">Voltar ao início</a>${error.status === 404 ? '' : ' <button class="btn btn--ghost btn--sm" type="button" onclick="location.reload()">Tentar novamente</button>'}</p>`;
  }

  function fillPanel(id, result, emptyText, label, render, loadPage) {
    const el = document.getElementById(id);
    if (!result.ok) { el.innerHTML = `<p role="alert">Não foi possível carregar ${escapeHTML(label)}: ${escapeHTML(errorMessage(result.error))}</p>`; return; }
    el.innerHTML = result.value.data.length ? result.value.data.map(render).join('') : `<p>${escapeHTML(emptyText)}</p>`;
    if (!loadPage || !result.value.hasMore) return;

    // "Carregar mais": a API devolve `hasMore`; cada clique busca a página seguinte.
    let page = 1;
    const more = document.createElement('button');
    more.type = 'button';
    more.className = 'btn btn--ghost';
    more.textContent = 'Carregar mais';
    const status = document.createElement('p');
    status.className = 'sr-only';
    status.setAttribute('role', 'status');
    el.append(more, status);
    more.addEventListener('click', async () => {
      setBusy(more, true, 'Carregando…');
      try {
        const next = await loadPage(page + 1);
        page += 1;
        const holder = document.createElement('div');
        holder.innerHTML = next.data.map(render).join('');
        const first = holder.firstElementChild;
        while (holder.firstChild) el.insertBefore(holder.firstChild, more);
        status.textContent = `${next.data.length} ${label} carregados.`;
        if (next.hasMore) setBusy(more, false); else more.remove();
        const target = first && (first.matches('a') ? first : first.querySelector('a'));
        if (target) target.focus(); else if (next.hasMore) more.focus();
      } catch (error) {
        setBusy(more, false);
        showToast(errorMessage(error, 'Não foi possível carregar mais.'), 'error');
        more.focus();
      }
    });
  }

  const coverLink = a => `<a href="album.html?id=${encodeURIComponent(a.id)}" title="${escapeHTML(a.title)}"><img src="${escapeHTML(encodeURI(a.cover || 'images/cover-placeholder.svg'))}" alt="${escapeHTML('Capa de ' + a.title)}" loading="lazy" onerror="this.onerror=null;this.src='images/cover-placeholder.svg'"></a>`;

  /* Estante: capas dos álbuns avaliados; a nota aparece no hover/focus. */
  async function setupShelf(handle, first) {
    const panel = document.getElementById('ratings-panel');
    if (!first.ok) { panel.innerHTML = `<p class="empty-state" role="alert">${escapeHTML(errorMessage(first.error))}</p>`; return null; }
    let { data: albums, hasMore } = first.value;
    for (let page = 2; hasMore && page <= 20; page++) { // shortcut: até 20 páginas (~480 álbuns), depois disso a estante fica parcial
      const next = await Api.userRatings(handle, { page });
      albums = albums.concat(next.data);
      hasMore = next.hasMore;
    }
    if (!albums.length) { panel.innerHTML = '<p class="empty-state">Nenhuma avaliação ainda.</p>'; return 0; }
    panel.innerHTML = '<div class="vitrine-bar"><span class="vitrine-count"></span><div class="vitrine-controls"><label>Agrupar por: <select id="shelf-group"><option value="rating">Nota</option><option value="year">Ano</option></select></label></div></div><div id="shelf"></div>';
    panel.querySelector('.vitrine-count').textContent = plural(albums.length, 'álbum avaliado', 'álbuns avaliados');
    const stars = v => `${String(v).replace('.', ',')} ${v === 1 ? 'estrela' : 'estrelas'}`;
    const tile = a => `<a class="shelf-item" href="album.html?id=${encodeURIComponent(a.id)}" aria-label="${escapeHTML(`${a.title}, ${stars(Number(a.userRating))}`)}"><img src="${escapeHTML(encodeURI(a.cover || 'images/cover-placeholder.svg'))}" alt="" loading="lazy" onerror="this.onerror=null;this.src='images/cover-placeholder.svg'"><span class="shelf-item__stars" aria-hidden="true">${renderStars(Number(a.userRating))}</span></a>`;
    const draw = () => {
      const byRating = document.getElementById('shelf-group').value === 'rating';
      const key = a => (byRating ? Number(a.userRating) : Number(a.year) || 0);
      const groups = new Map();
      albums.forEach(a => groups.set(key(a), [...(groups.get(key(a)) || []), a]));
      document.getElementById('shelf').innerHTML = [...groups.keys()].sort((x, y) => y - x).map(k =>
        `<section class="shelf-group"><h3>${escapeHTML(byRating ? stars(k) : k || 'Sem ano')}</h3><div class="shelf-grid">${groups.get(k).map(tile).join('')}</div></section>`).join('');
    };
    document.getElementById('shelf-group').addEventListener('change', draw);
    draw();
    return albums.length;
  }

  // "3 escutas" com o número em destaque; o botão de seguidores/seguindo repinta pelo mesmo caminho.
  function countHTML(n, singular, pluralForm) {
    return `<strong>${Number(n).toLocaleString('pt-BR')}</strong> ${plural(n, singular, pluralForm).replace(/^\S+ /, '')}`;
  }
  function setCount(id, n, singular, pluralForm) {
    const el = document.getElementById(id);
    el.dataset.count = n;
    el.innerHTML = countHTML(n, singular, pluralForm);
  }
});

/* Spotify no próprio perfil: botão discreto para conectar e, conectado, a aba "Spotify" (carrega ao abrir).
   Sem as variáveis no servidor (available=false) nada aparece. */
async function renderSpotifyBox() {
  const tab = document.getElementById('spotify-tab');
  const connect = document.getElementById('spotify-connect');
  let status;
  try { status = await Api.spotifyStatus(); } catch { return; }
  if (!status.available) return;
  if (!status.connected) { connect.hidden = false; return; }
  tab.hidden = false;
  tab.addEventListener('click', () => loadSpotifyPanel(status), { once: true });
  if (tab.classList.contains('is-active')) loadSpotifyPanel(status);
}

async function loadSpotifyPanel(status) {
  const panel = document.getElementById('spotify-panel');
  panel.innerHTML = '<p role="status">Carregando…</p>';
  let body;
  try {
    const items = (await Api.spotifyRecent()).items || [];
    body = items.length
      ? `<ul class="spotify-recent">${items.map(t => `<li><a href="${t.albumId ? `album.html?id=${encodeURIComponent(t.albumId)}` : `search.html?q=${encodeURIComponent(t.searchQuery)}`}"><img src="${escapeHTML(encodeURI(t.cover))}" alt="Capa de ${escapeHTML(t.albumTitle)}" width="40" height="40" loading="lazy"><span class="spotify-recent__text"><strong>${escapeHTML(t.trackTitle)}</strong><small>${escapeHTML(t.artist)} em ${escapeHTML(t.albumTitle)}</small></span><time datetime="${escapeHTML(t.playedAt)}">${escapeHTML(relativeTime(t.playedAt))}</time></a></li>`).join('')}</ul>`
      : '<p class="empty-state">Nenhuma faixa recente com capa.</p>';
  } catch (error) {
    body = `<p class="empty-state">${escapeHTML(errorMessage(error))}</p>`;
  }
  panel.innerHTML = `<h2 class="spotify-recent__title">Ouvidos recentemente</h2>${body}
    <p class="spotify-foot">Conectado${status.displayName ? ` como ${escapeHTML(status.displayName)}` : ''}. <button class="stat-btn" type="button" id="spotify-disconnect">Desconectar</button></p>`;
  document.getElementById('spotify-disconnect').addEventListener('click', async ({ currentTarget: button }) => {
    button.disabled = true;
    try {
      await Api.disconnectSpotify();
      showToast('Spotify desconectado.');
      location.reload();
    } catch (error) {
      showToast(errorMessage(error), 'error');
      button.disabled = false;
    }
  });
}

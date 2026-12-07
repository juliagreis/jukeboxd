/* Perfis públicos e próprio perfil — dados reais da API (diário, resenhas de álbuns e
   faixas, favoritos, listas, seguidores/seguindo, edição de perfil e avatar). */
document.addEventListener('DOMContentLoaded', async () => {
  const AVATAR_TYPES = ['image/png', 'image/jpeg', 'image/webp'];
  const AVATAR_MAX_BYTES = 2_000_000; // mesmo limite do servidor (AvatarStorage)
  const head = document.getElementById('profile-head');
  const params = new URLSearchParams(location.search);
  await (window.JukeboxdSessionReady || Promise.resolve(null));
  const me = Session.user;
  const handle = params.get('handle') || (params.get('id') ? '' : me?.handle);
  if (!handle) {
    head.innerHTML = `<p role="alert">Perfil não encontrado. ${me ? '' : '<a href="login.html?next=profile.html">Entre</a> para ver o seu perfil ou '}<a href="index.html">volte ao início</a>.</p>`;
    return;
  }
  setupTabs(document.querySelector('.tabs[role="tablist"]'));
  head.innerHTML = '<p role="status">Carregando perfil…</p>';

  // Cada lista falha sozinha: um erro em "diário" não esconde o resto do perfil.
  const settle = promise => promise.then(value => ({ ok: true, value }), error => ({ ok: false, error }));

  try {
    const { data: user } = await Api.user(handle);
    const [ratingsRes, diary, reviews, favorites, lists, followers, following] = await Promise.all([
      settle(Api.userRatings(handle)), settle(Api.userDiary(handle)), settle(Api.userReviews(handle)),
      settle(Api.userFavorites(handle)), settle(Api.userLists(handle)), settle(Api.userFollowers(handle)),
      settle(Api.userFollowing(handle)),
    ]);
    const rows = result => (result.ok ? result.value.data : []);
    const isMe = Boolean(me && me.id === user.id);
    document.getElementById('page-title').textContent = `${user.name} — Jukeboxd`;
    document.title = `${user.name} — Jukeboxd`;
    const counts = user.counts || {};
    const followersTotal = counts.followers ?? rows(followers).length;

    head.innerHTML = `<div class="profile-head__avatar"><img id="profile-avatar" src="${escapeHTML(user.avatar || '')}" alt="Foto de perfil de ${escapeHTML(user.name)}"></div>
      <div><h1>${escapeHTML(user.name)}</h1><p class="profile-head__handle">${escapeHTML(user.handle)} · membro desde ${escapeHTML(user.joined || '')}</p>${user.bio ? `<p class="profile-head__bio">${escapeHTML(user.bio)}</p>` : ''}
        <ul class="profile-head__stats" aria-label="Resumo do perfil"><li><strong>${counts.diary ?? rows(diary).length}</strong> escutas</li><li><strong>${rows(lists).length}</strong> listas</li><li><strong id="follower-count">${followersTotal}</strong> seguidores</li><li><strong>${counts.following ?? rows(following).length}</strong> seguindo</li></ul></div>
      <div class="profile-head__actions">${isMe
        ? '<button class="btn btn--ghost" id="edit-profile" type="button">Editar perfil</button> <button class="btn btn--ghost" id="avatar-btn" type="button">Trocar avatar</button><input id="avatar-upload" type="file" accept="image/png,image/jpeg,image/webp" hidden aria-label="Escolher imagem de avatar"> <a class="btn btn--ghost" href="stats.html">Ver estatísticas</a><p class="field__error" id="avatar-error" role="alert"></p><p class="field__hint">PNG, JPEG ou WebP, até 2 MB.</p>'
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
      ? `<span class="profile-showcase__tag">${escapeHTML(showcase.label)}</span><div class="profile-showcase__title"><a href="album.html?id=${encodeURIComponent(scAlbum.id)}">${escapeHTML(scAlbum.title)}</a></div><p class="profile-showcase__artist">${escapeHTML(scAlbum.artist)}${scAlbum.year ? ` · ${escapeHTML(scAlbum.year)}` : ''}</p>`
      : `<span class="profile-showcase__tag">${escapeHTML(showcase.label)}</span><p class="profile-showcase__empty">Nenhum álbum nesta categoria ainda.</p>`;
    showcaseEl.innerHTML = `<div class="hero__disc profile-showcase__disc"><div class="disc"><div class="disc-label">${escapeHTML(showcase.label)}</div></div><div class="hero__sleeve">${scSleeve}</div></div><div class="profile-showcase__info">${scInfo}</div>`;

    const connections = document.createElement('section');
    connections.className = 'profile-connections';
    connections.setAttribute('aria-label', 'Seguidores e seguindo');
    connections.innerHTML = `<details><summary>Seguidores (${rows(followers).length})</summary>${peopleList(followers)}</details><details><summary>Seguindo (${rows(following).length})</summary>${peopleList(following)}</details>`;
    head.insertAdjacentElement('afterend', showcaseEl);
    showcaseEl.insertAdjacentElement('afterend', connections);

    /* ---- vitrine de avaliações (capas de LP com ordenação e filtros) ------- */
    setupRatingsShowcase(handle, ratingsRes);

    const renderDiary = d => {
      const href = d.trackId ? `track.html?id=${encodeURIComponent(d.trackId)}` : `album.html?id=${encodeURIComponent(d.albumId)}`;
      return `<a class="diary-row" href="${href}"><time datetime="${escapeHTML(d.date)}">${new Date(`${d.date}T12:00:00`).toLocaleDateString('pt-BR')}</time><span class="cover"><img src="${escapeHTML(d.album.cover)}" alt=""></span><span>${escapeHTML(d.track?.title || d.album.title)} <span style="color:var(--text-muted)">— ${escapeHTML(d.album.artist)}${d.track ? ` · ${escapeHTML(d.album.title)}` : ''}</span></span>${d.rating ? renderStars(Number(d.rating)) : ''}</a>`;
    };
    fillPanel('diary-panel', diary, 'Nenhuma escuta registrada.', 'diário', renderDiary, page => Api.userDiary(handle, { page }));
    const renderReview = r => {
      const isTrack = Boolean(r.trackId);
      const title = isTrack ? r.track.title : r.album.title;
      const href = isTrack ? `track.html?id=${encodeURIComponent(r.trackId)}` : `album.html?id=${encodeURIComponent(r.albumId)}`;
      return `<article class="review"><div><div class="review__head"><strong>${escapeHTML(title)}</strong><span class="pill">${isTrack ? 'Faixa' : 'Álbum'}</span>${r.rating ? renderStars(Number(r.rating)) : ''}<time datetime="${escapeHTML(r.date)}">${new Date(r.date).toLocaleDateString('pt-BR')}</time></div><p class="review__body">${escapeHTML(r.body)}</p><a href="${href}">Ver ${isTrack ? 'faixa' : 'álbum'}<span class="sr-only"> ${escapeHTML(title)}</span></a></div></article>`;
    };
    fillPanel('reviews-panel', reviews, 'Nenhuma resenha publicada.', 'resenhas', renderReview, page => Api.userReviews(handle, { page }));
    fillPanel('favorites-panel', favorites, 'Nenhum álbum favoritado.', 'favoritos', albumTileHTML);
    fillPanel('lists-panel', lists, 'Nenhuma lista criada.', 'listas', l => `<a class="card list-card" href="list-detail.html?id=${encodeURIComponent(l.id)}"><div class="list-card__covers"></div><div class="list-card__title">${escapeHTML(l.title)}</div><div class="list-card__meta">${Number(l.itemsCount || 0)} álbuns · ${icon('heart')}<span class="sr-only">curtidas:</span> ${Number(l.likesCount || 0)}</div></a>`);

    /* ---- seguir -------------------------------------------------------- */
    document.getElementById('follow-btn')?.addEventListener('click', async event => {
      const button = event.currentTarget;
      button.disabled = true;
      try {
        if (user.following) await Api.unfollowUser(user.handle); else await Api.followUser(user.handle);
        user.following = !user.following;
        counts.followers = Number(counts.followers ?? followersTotal) + (user.following ? 1 : -1);
        document.getElementById('follower-count').textContent = counts.followers;
        button.textContent = user.following ? 'Seguindo' : 'Seguir';
        button.setAttribute('aria-pressed', String(user.following));
        button.classList.toggle('btn--primary', !user.following);
        button.classList.toggle('btn--ghost', user.following);
        showToast(user.following ? `Você segue ${user.name}.` : `Você deixou de seguir ${user.name}.`);
      } catch (error) { showToast(errorMessage(error), 'error'); } finally { button.disabled = false; }
    });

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
    avatarButton?.addEventListener('click', () => avatarInput.click());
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
        document.getElementById('profile-avatar').src = data.avatar;
        document.querySelectorAll('.nav__avatar img').forEach(img => { img.src = data.avatar; });
        showToast('Avatar atualizado.');
      } catch (error) {
        avatarError.textContent = error.errors?.avatar?.join(' ') || (error.status === 413 ? 'A imagem deve ter no máximo 2 MB.' : errorMessage(error, 'Não foi possível enviar a imagem.'));
      } finally { setBusy(avatarButton, false); avatarButton.focus(); }
    });
  } catch (error) {
    head.innerHTML = `<p role="alert">${escapeHTML(error.status === 404 ? 'Perfil não encontrado.' : errorMessage(error, 'Não foi possível carregar o perfil.'))}</p><p><a href="index.html">Voltar ao início</a>${error.status === 404 ? '' : ' · <button class="btn btn--ghost btn--sm" type="button" onclick="location.reload()">Tentar novamente</button>'}</p>`;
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

  function peopleList(result) {
    if (!result.ok) return `<p role="alert">${escapeHTML(errorMessage(result.error))}</p>`;
    const people = result.value.data;
    return people.length
      ? `<ul>${people.map(person => `<li><a href="profile.html?handle=${encodeURIComponent(person.handle.replace(/^@/, ''))}">${escapeHTML(person.name)} <span>${escapeHTML(person.handle)}</span></a></li>`).join('')}</ul>`
      : '<p>Ninguém por aqui ainda.</p>';
  }

  function setupRatingsShowcase(targetHandle, initialResult) {
    const panel = document.getElementById('ratings-panel');
    if (!panel) return;
    if (!initialResult.ok) {
      panel.innerHTML = `<p class="empty-state" role="alert">${escapeHTML(errorMessage(initialResult.error))}</p>`;
      return;
    }

    const state = { sort: 'recent', genre: '', minRating: '', page: 1 };
    const genres = initialResult.value.genres || [];
    const genreOptions = ['<option value="">Todos os gêneros</option>']
      .concat(genres.map(g => `<option value="${escapeHTML(g)}">${escapeHTML(g)}</option>`))
      .join('');

    panel.innerHTML = `
      <div class="vitrine-bar">
        <span class="vitrine-count" id="vitrine-count" role="status"></span>
        <div class="vitrine-controls">
          <select id="vitrine-sort" aria-label="Ordenar avaliações">
            <option value="recent">Mais recentes</option>
            <option value="rating_desc">Maior nota</option>
            <option value="rating_asc">Menor nota</option>
            <option value="title">Ordem alfabética (A–Z)</option>
            <option value="year">Ano do álbum</option>
          </select>
          <select id="vitrine-genre" aria-label="Filtrar por gênero">${genreOptions}</select>
          <select id="vitrine-min" aria-label="Filtrar por nota mínima">
            <option value="">Todas as notas</option>
            <option value="5">5 estrelas</option>
            <option value="4">4+ estrelas</option>
            <option value="3">3+ estrelas</option>
          </select>
        </div>
      </div>
      <div class="lp-grid" id="vitrine-grid"></div>
      <div id="vitrine-more-wrap" style="margin-top:24px;text-align:center"></div>`;

    const countEl = document.getElementById('vitrine-count');
    const gridEl = document.getElementById('vitrine-grid');
    const moreWrap = document.getElementById('vitrine-more-wrap');
    const sortEl = document.getElementById('vitrine-sort');
    const genreEl = document.getElementById('vitrine-genre');
    const minEl = document.getElementById('vitrine-min');

    const renderLP = a => {
      const cover = a.cover || 'images/cover-placeholder.svg';
      const favBadge = a.favorited ? `<span title="Favorito">${icon('heart', { filled: true })}</span>` : '';
      const revBadge = a.reviewed ? '<span class="lp-badge-muted" title="Com resenha">resenha</span>' : '';
      return `<a class="lp-card" href="album.html?id=${encodeURIComponent(a.id)}">
        <div class="lp-stage">
          <div class="lp-disc" aria-hidden="true"></div>
          <div class="lp-sleeve"><img src="${escapeHTML(cover)}" alt="${escapeHTML('Capa de ' + a.title)}" loading="lazy" onerror="this.onerror=null;this.src='images/cover-placeholder.svg'"></div>
        </div>
        <div class="lp-meta">
          <span class="lp-title">${escapeHTML(a.title)}</span>
          <span class="lp-artist">${escapeHTML(a.artist)}${a.year ? ` · ${escapeHTML(a.year)}` : ''}</span>
          <div class="lp-foot">${renderStars(Number(a.userRating || 0))}<span class="lp-badges">${favBadge}${revBadge}</span></div>
        </div>
      </a>`;
    };

    const renderResponse = (payload, append = false) => {
      const total = Number(payload.total || 0);
      countEl.textContent = total === 1 ? '1 álbum avaliado' : `${total} álbuns avaliados`;
      const items = payload.data || [];
      if (!append) {
        gridEl.innerHTML = items.length
          ? items.map(renderLP).join('')
          : '<p class="empty-state" style="grid-column:1/-1">Nenhuma avaliação encontrada com esses filtros.</p>';
      } else {
        gridEl.insertAdjacentHTML('beforeend', items.map(renderLP).join(''));
      }
      moreWrap.innerHTML = '';
      if (payload.hasMore) {
        const btn = document.createElement('button');
        btn.type = 'button';
        btn.className = 'btn btn--ghost';
        btn.textContent = 'Carregar mais';
        btn.addEventListener('click', async () => {
          setBusy(btn, true, 'Carregando…');
          try {
            state.page += 1;
            const next = await Api.userRatings(targetHandle, queryParams());
            renderResponse(next, true);
          } catch (error) {
            state.page -= 1;
            setBusy(btn, false);
            showToast(errorMessage(error, 'Não foi possível carregar mais.'), 'error');
          }
        });
        moreWrap.appendChild(btn);
      }
    };

    const queryParams = () => {
      const q = { sort: state.sort, page: state.page };
      if (state.genre) q.genre = state.genre;
      if (state.minRating) q.minRating = state.minRating;
      return q;
    };

    const reload = async () => {
      state.page = 1;
      gridEl.innerHTML = '<p class="empty-state" style="grid-column:1/-1" role="status">Carregando avaliações…</p>';
      moreWrap.innerHTML = '';
      try {
        const res = await Api.userRatings(targetHandle, queryParams());
        renderResponse(res, false);
      } catch (error) {
        gridEl.innerHTML = `<p class="empty-state" style="grid-column:1/-1" role="alert">${escapeHTML(errorMessage(error))}</p>`;
      }
    };

    sortEl.addEventListener('change', () => { state.sort = sortEl.value; reload(); });
    genreEl.addEventListener('change', () => { state.genre = genreEl.value; reload(); });
    minEl.addEventListener('change', () => { state.minRating = minEl.value; reload(); });

    renderResponse(initialResult.value, false);
  }
});

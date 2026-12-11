/* Jukeboxd: detalhe de álbum conectado à API (notas, resenhas, favorito, diário, listas). */
document.addEventListener('DOMContentLoaded', async () => {
  const id = qs('id');
  const page = document.getElementById('detail-head');
  if (!id) { page.innerHTML = '<p role="alert">Álbum não informado. <a href="search.html">Buscar álbuns</a></p>'; return; }
  page.innerHTML = '<p role="status">Carregando álbum…</p>';
  try {
    // 4 chamadas em paralelo, com a sessão; a cópia do cache desenha na hora e a página recarrega se a rede trouxer algo diferente
    const sessionReady = window.JukeboxdSessionReady || Promise.resolve(null);
    await Api.swr(() => Promise.all([Api.album(id), Api.albumTracks(id), Api.reviews(id), Api.albumRelated(id)]), async ([{ data: album }, { data: tracks }, { data: initialReviews }, { data: related }]) => {
    await sessionReady;
    const loggedIn = Session.isLoggedIn;
    const me = Session.user;
    let headerRating = null;
    let onHeaderRated = () => {}; // a nota do topo também preenche a nota da resenha
    let syncClearButton = () => {};
    let reviews = initialReviews;
    document.getElementById('page-title').textContent = `${album.title} no Jukeboxd`;
    document.title = `${album.title} no Jukeboxd`;
    const ownerActions = `<div class="rate-box">
        <span class="rate-box__label" id="rate-label">Avaliar:</span><span id="header-rating-input"></span>
        <button class="btn btn--ghost btn--sm" id="clear-rating" type="button" hidden>Remover nota</button>
      </div>
      <button class="btn btn--ghost" id="fav-btn" type="button"></button>
      <button class="btn btn--subtle" id="listen-btn" type="button">Registrar escuta</button>
      <button class="btn btn--subtle" id="add-list-btn" type="button">Adicionar a uma lista</button>`;
    const visitorAction = `<a class="btn btn--primary" href="login.html?next=${encodeURIComponent('album.html?id=' + album.id)}">Entre para avaliar</a>`;
    page.innerHTML = `<div class="detail-head__cover"><img src="${escapeHTML(album.cover)}" alt="Capa do álbum ${escapeHTML(album.title)}" width="500" height="500" fetchpriority="high" decoding="async">
    </div>
    <div>
      <p class="detail-head__kind">Álbum${album.year ? ` de ${escapeHTML(album.year)}` : ''}</p>
      <h1>${escapeHTML(album.title)}</h1>
      <p class="detail-head__artist">por <a href="artist.html?id=${encodeURIComponent(album.artistId)}">${escapeHTML(album.artist)}</a></p>
      <div class="detail-head__meta">${album.genre ? `
        <a class="pill pill--accent" href="search.html?type=albums&genre=${encodeURIComponent(album.genre)}" title="Ver mais álbuns de ${escapeHTML(album.genre)}">${escapeHTML(album.genre)}</a>` : `
        <span class="pill pill--accent">Sem gênero</span>`}${album.year ? `
        <a class="pill" href="search.html?type=albums&year=${encodeURIComponent(album.year)}" title="Ver mais álbuns de ${escapeHTML(album.year)}">${escapeHTML(album.year)}</a>` : ''}
        <span class="pill">${plural(tracks.length, 'faixa')}</span></div>
      <div class="detail-head__stats">
        <div class="detail-head__stat" id="stat-rating-box"></div>
        <div class="detail-head__stat" id="stat-ratings-box"></div>
        <div class="detail-head__stat" id="stat-reviews-box"></div>
      </div>
      <div class="detail-head__actions">${loggedIn ? ownerActions : visitorAction}</div>
    </div>`;

    const statHTML = (value, label) => `<strong>${escapeHTML(value)}</strong>${escapeHTML(label)}`;
    function paintStats(data) {
      const count = Number(data.ratingsCount || 0);
      document.getElementById('stat-rating-box').innerHTML = count > 0 ? statHTML(Number(data.rating || 0).toFixed(1), 'nota média') : statHTML('—', 'sem notas ainda');
      document.getElementById('stat-ratings-box').innerHTML = statHTML(count.toLocaleString('pt-BR'), count === 1 ? 'avaliação' : 'avaliações');
    }
    paintStats(album);
    async function refreshStats() {
      try {
        paintStats((await Api.album(album.id)).data);
      } catch (_) { /* as notas já foram salvas; o resumo atualiza no próximo carregamento */ }
    }

    if (loggedIn) {
      const clearButton = document.getElementById('clear-rating');
      const syncClear = syncClearButton = value => { clearButton.hidden = !(Number(value) > 0); };
      syncClear(album.userRating);
      headerRating = buildRatingInput(document.getElementById('header-rating-input'), Number(album.userRating || 0) / 2, async value => {
        try { await Api.rateAlbum(album.id, value); onHeaderRated(value); syncClear(value); showToast(`Avaliação salva: ${String(value).replace('.', ',')} de 5.`); refreshStats(); }
        catch (error) { showToast(errorMessage(error, 'Não foi possível salvar a nota.'), 'error'); }
      }, 'Sua nota para este álbum');
      document.getElementById('clear-rating').addEventListener('click', async event => {
        const button = event.currentTarget;
        button.disabled = true;
        try { await Api.removeRating(album.id); headerRating.setValue(0); onHeaderRated(0); syncClear(0); showToast('Nota removida.'); refreshStats(); }
        catch (error) { showToast(errorMessage(error), 'error'); }
        finally { button.disabled = false; }
      });

      const fav = document.getElementById('fav-btn');
      let favorited = Boolean(album.favorited);
      const paintFav = () => { fav.innerHTML = `${icon('heart', { filled: favorited })} ${favorited ? 'Favoritado' : 'Favoritar'}`; fav.setAttribute('aria-pressed', String(favorited)); fav.classList.toggle('btn--primary', favorited); fav.classList.toggle('btn--ghost', !favorited); };
      paintFav();
      fav.addEventListener('click', async () => {
        fav.disabled = true;
        try { favorited ? await Api.unfavorite(album.id) : await Api.favorite(album.id); favorited = !favorited; paintFav(); showToast(favorited ? 'Álbum favoritado.' : 'Álbum removido dos favoritos.'); }
        catch (error) { showToast(errorMessage(error), 'error'); }
        finally { fav.disabled = false; }
      });

      document.getElementById('listen-btn').addEventListener('click', async event => {
        const stars = [0.5, 1, 1.5, 2, 2.5, 3, 3.5, 4, 4.5, 5].map(v => [String(v), `${String(v).replace('.', ',')} ${v === 1 ? 'estrela' : 'estrelas'}`]);
        const saved = await openDialog({
          title: 'Registrar escuta',
          description: album.title,
          submitLabel: 'Registrar',
          fields: [{ name: 'rating', label: 'Nota (opcional)', type: 'select', value: '', hint: 'Se escolher uma nota, ela também vale como sua avaliação do álbum.', options: [['', 'Sem nota'], ...stars] }],
          onSubmit: values => Api.logListen(album.id, new Date().toISOString().slice(0, 10), undefined, values.rating ? Number(values.rating) : undefined).then(() => values),
        });
        if (!saved) return;
        if (saved.rating) { const value = Number(saved.rating); headerRating.setValue(value); onHeaderRated(value); syncClear(value); refreshStats(); }
        showToast(saved.rating ? 'Escuta e nota registradas.' : 'Escuta registrada no seu diário.');
      });

      document.getElementById('add-list-btn').addEventListener('click', async event => {
        const button = event.currentTarget;
        setBusy(button, true, 'Carregando…');
        let mine;
        try { mine = (await Api.lists({ filter: 'mine' })).data.filter(list => list.userId === me.id); }
        catch (error) { showToast(errorMessage(error, 'Não foi possível carregar suas listas.'), 'error'); return; }
        finally { setBusy(button, false); }
        if (!mine.length) {
          const create = await confirmDialog({ title: 'Você ainda não tem listas', message: 'Crie sua primeira lista para guardar este álbum.', confirmLabel: 'Ir para minhas listas' });
          if (create) location.href = 'lists.html';
          return;
        }
        const added = await openDialog({
          title: 'Adicionar a uma lista',
          description: `Escolha a lista para “${album.title}”.`,
          submitLabel: 'Adicionar',
          fields: [
            { name: 'list', label: 'Lista', type: 'select', options: mine.map(list => [list.id, list.title]) },
            { name: 'note', label: 'Nota (opcional)', max: 500, hint: 'Até 500 caracteres.' },
          ],
          aliases: { albumId: 'list', album_id: 'list' },
          onSubmit: values => Api.addListItem(values.list, album.id, values.note || undefined),
        });
        if (added) showToast('Álbum adicionado à lista.');
      });
    }

    document.getElementById('tracklist').innerHTML = tracks.length ? tracks.map(t => `<li><span class="n">${String(t.n).padStart(2, '0')}</span><span>${t.id ? `<a href="track.html?id=${encodeURIComponent(t.id)}">${escapeHTML(t.title)}</a>` : escapeHTML(t.title)}</span><span class="len">${escapeHTML(t.len || '')}</span>
    </li>`).join('') : '<li>Faixas ainda não disponíveis.</li>';

    /* ---- resenhas -------------------------------------------------------- */
    const reviewsEl = document.getElementById('reviews-list');
    const countEl = document.getElementById('stat-reviews-box');
    function renderReviews() {
      countEl.innerHTML = statHTML(reviews.length, reviews.length === 1 ? 'resenha' : 'resenhas');
      reviewsEl.innerHTML = reviews.length
        ? reviews.map(review => reviewHTML(review, { loggedIn, mine: loggedIn && review.userId === me.id })).join('')
        : '<p class="empty-state">Ainda não há resenhas para este álbum.</p>';
      // vindo do feed (#review-id): rola até a resenha e destaca
      if (location.hash.startsWith('#review-')) document.getElementById(decodeURIComponent(location.hash.slice(1)))?.scrollIntoView({ block: 'center' });
    }
    async function reloadReviews() {
      reviews = (await Api.reviews(album.id)).data;
      renderReviews();
    }
    renderReviews();

    bindReviewActions(reviewsEl, {
      getReviews: () => reviews,
      reload: reloadReviews,
      loggedIn,
      editTitle: 'Editar resenha',
      deleteTitle: 'Excluir esta resenha?',
      afterDelete: () => document.getElementById('reviews-heading')?.focus()
    });

    /* ---- formulário de resenha --------------------------------------------- */
    const form = document.getElementById('review-form');
    const bodyInput = document.getElementById('review-body');
    bodyInput.name = 'body';
    bodyInput.maxLength = 5000;
    bodyInput.setAttribute('aria-required', 'true');
    document.getElementById('reviews-heading').tabIndex = -1;
    if (!loggedIn) {
      form.innerHTML = `<p><a href="login.html?next=${encodeURIComponent('album.html?id=' + album.id)}">Entre</a> para avaliar e escrever uma resenha.</p>`;
    } else {
      let pendingRating = Number(album.userRating || 0) / 2;
      const ratingHost = document.getElementById('review-rating-input');
      const reviewRating = buildRatingInput(ratingHost, pendingRating, value => { pendingRating = value; setFieldError(ratingHost, ''); }, 'Nota da resenha');
      onHeaderRated = value => { pendingRating = value; reviewRating.setValue(value); };
      form.noValidate = true;
      form.addEventListener('submit', async event => {
        event.preventDefault();
        clearFormErrors(form);
        const bodyOk = validateInputs([{ input: bodyInput, required: true, requiredMessage: 'Escreva sua resenha.', min: 3, max: 5000 }]);
        const ratingOk = pendingRating > 0;
        if (!ratingOk) { setFieldError(ratingHost, 'Escolha uma nota de 0,5 a 5 estrelas.'); if (bodyOk) ratingHost.querySelector('button').focus(); }
        if (!bodyOk || !ratingOk) return;
        const submitButton = form.querySelector('[type="submit"]');
        setBusy(submitButton, true, 'Publicando…');
        try {
          await Api.rateAlbum(album.id, pendingRating);
          headerRating?.setValue(pendingRating);
          syncClearButton(pendingRating);
          await Api.createReview(album.id, bodyInput.value.trim());
          bodyInput.value = '';
          await reloadReviews();
          refreshStats();
          showToast('Resenha publicada.');
          document.getElementById('reviews-heading').focus();
        } catch (error) { applyApiErrors(form, error); }
        finally { setBusy(submitButton, false); }
      });
    }

    if (loggedIn) {
      Api.albumFriends(album.id).then(({ data }) => {
        if (!data.length) return;
        document.getElementById('friends-list').innerHTML = data.map(({ user, rating }) => `<li><a href="${profileHref(user)}" aria-label="Perfil de ${escapeHTML(user.name)}">${avatarHTML(user, 42)}</a>
          <div class="who">${userLink(user, escapeHTML(user.name))}<span>${renderStars(rating)}</span></div>
        </li>`).join('');
        document.getElementById('friends-card').hidden = false;
      }).catch(() => { /* o bloco é opcional: sem ele a página segue igual */ });
    }
    document.getElementById('side-artist-name').textContent = album.artist;
    document.getElementById('more-from-artist').innerHTML = (related.moreFromArtist || []).map(a => `<a href="album.html?id=${encodeURIComponent(a.id)}" class="cover" title="${escapeHTML(a.title)}"><img src="${escapeHTML(a.cover)}" alt="${escapeHTML(a.title)}"></a>`).join('') || '<p class="hint">Sem outros álbuns cadastrados.</p>';
    }, { rerender: false });
  } catch (error) {
    page.innerHTML = `<div role="alert"><p>${escapeHTML(error.status === 404 ? 'Álbum não encontrado.' : errorMessage(error, 'Não foi possível carregar o álbum.'))}</p><a href="search.html">Voltar à busca</a></div>`;
  }
});

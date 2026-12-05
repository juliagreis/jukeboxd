/* Jukeboxd — detalhe de álbum conectado à API. */
document.addEventListener('DOMContentLoaded', async () => {
  await (window.JukeboxdSessionReady || Promise.resolve(null));
  const id = qs('id');
  const page = document.getElementById('detail-head');
  if (!id) { page.textContent = 'Álbum não informado.'; return; }
  page.innerHTML = '<p role="status">Carregando álbum…</p>';
  try {
    const [{ data: album }, { data: tracks }, { data: reviews }, { data: related }] = await Promise.all([Api.album(id), Api.albumTracks(id), Api.reviews(id), Api.albumRelated(id)]);
    document.getElementById('page-title').textContent = `${album.title} — Jukeboxd`;
    const loggedIn = Session.isLoggedIn;
    page.innerHTML = `<div class="detail-head__cover"><img src="${escapeHTML(album.cover)}" alt="Capa do álbum ${escapeHTML(album.title)}"></div><div><p class="detail-head__kind">Álbum · ${album.year || '—'}</p><h1>${escapeHTML(album.title)}</h1><p class="detail-head__artist">por <a href="artist.html?id=${encodeURIComponent(album.artistId)}">${escapeHTML(album.artist)}</a></p><div class="detail-head__meta"><span class="pill pill--accent">${escapeHTML(album.genre || 'Sem gênero')}</span><span class="pill">${album.year || '—'}</span><span class="pill">${tracks.length} faixas</span></div><div class="detail-head__stats"><div class="detail-head__stat"><strong>${Number(album.rating || 0).toFixed(1)}</strong>nota média</div><div class="detail-head__stat"><strong>${Number(album.ratingsCount || 0).toLocaleString('pt-BR')}</strong>avaliações</div><div class="detail-head__stat"><strong id="review-count">${reviews.length}</strong>resenhas</div></div><div class="detail-head__actions">${loggedIn ? `<div class="rate-box"><span class="rate-box__label">Avaliar:</span><span id="header-rating-input"></span><button class="btn btn--ghost btn--sm" id="clear-rating" type="button">Remover nota</button></div><button class="btn btn--ghost" id="fav-btn" type="button">♡ Favoritar</button><button class="btn btn--subtle" id="listen-btn" type="button">Registrar escuta</button>` : '<a class="btn btn--primary" href="login.html">Entre para avaliar</a>'}</div></div>`;

    if (loggedIn) {
      buildRatingInput(document.getElementById('header-rating-input'), Number(album.userRating || 0) / 2, async value => {
        try { await Api.rateAlbum(album.id, value); showToast('Avaliação salva.'); location.reload(); }
        catch (error) { showToast(error.message); }
      });
      document.getElementById('clear-rating').addEventListener('click', async () => {
        try { await Api.removeRating(album.id); location.reload(); } catch (error) { showToast(error.message); }
      });
      const fav = document.getElementById('fav-btn');
      let favorited = Boolean(album.favorited);
      const paintFav = () => { fav.textContent = favorited ? '♥ Favoritado' : '♡ Favoritar'; fav.classList.toggle('btn--primary', favorited); fav.classList.toggle('btn--ghost', !favorited); };
      paintFav();
      fav.addEventListener('click', async () => {
        try { favorited ? await Api.unfavorite(album.id) : await Api.favorite(album.id); favorited = !favorited; paintFav(); }
        catch (error) { showToast(error.message); }
      });
      document.getElementById('listen-btn').addEventListener('click', async () => {
        try { await Api.logListen(album.id, new Date().toISOString().slice(0, 10)); showToast('Escuta registrada no seu diário.'); }
        catch (error) { showToast(error.message); }
      });
    }

    document.getElementById('tracklist').innerHTML = tracks.length ? tracks.map(t => `<li><span class="n">${String(t.n).padStart(2, '0')}</span><span>${escapeHTML(t.title)}</span><span class="len">${escapeHTML(t.len || '')}</span></li>`).join('') : '<li>Faixas ainda não disponíveis.</li>';
    const reviewsEl = document.getElementById('reviews-list');
    reviewsEl.innerHTML = reviews.length ? reviews.map(review => `<article class="review"><div class="review__avatar"><img src="${escapeHTML(review.user?.avatar || '')}" alt="${escapeHTML(review.user?.name || 'Usuário')}"></div><div><div class="review__head"><strong>${escapeHTML(review.user?.name || 'Usuário')}</strong>${renderStars(Number(review.rating || 0))}<time>${new Date(review.date).toLocaleDateString('pt-BR')}</time></div><p class="review__body">${escapeHTML(review.body)}</p><div class="review__footer">${loggedIn ? `<button class="btn btn--ghost btn--sm" data-like-review="${escapeHTML(review.id)}" data-liked="${Boolean(review.liked)}">${review.liked ? '♥' : '♡'} ${Number(review.likesCount || 0)}</button><button class="btn btn--ghost btn--sm" data-comment-review="${escapeHTML(review.id)}">Comentários (${Number(review.commentsCount || 0)})</button>${review.userId === Session.user.id ? `<button class="btn btn--ghost btn--sm" data-edit-review="${escapeHTML(review.id)}">Editar</button><button class="btn btn--ghost btn--sm" data-delete-review="${escapeHTML(review.id)}">Excluir</button>` : ''}` : `<span>${Number(review.likesCount || 0)} curtidas · ${Number(review.commentsCount || 0)} comentários</span>`}</div><div data-comments-for="${escapeHTML(review.id)}" hidden></div></div></article>`).join('') : '<p style="color:var(--text-muted);padding:20px 0">Ainda não há resenhas para este álbum.</p>';
    reviewsEl.querySelectorAll('[data-like-review]').forEach(button => button.addEventListener('click', async () => {
      const liked = button.dataset.liked === 'true';
      try { const { data } = liked ? await Api.unlikeReview(button.dataset.likeReview) : await Api.likeReview(button.dataset.likeReview); button.dataset.liked = String(data.liked); button.textContent = `${data.liked ? '♥' : '♡'} ${data.likesCount}`; }
      catch (error) { showToast(error.message); }
    }));
    reviewsEl.querySelectorAll('[data-comment-review]').forEach(button => button.addEventListener('click', async () => {
      const target = reviewsEl.querySelector(`[data-comments-for="${CSS.escape(button.dataset.commentReview)}"]`);
      try {
        const { data: comments } = await Api.reviewComments(button.dataset.commentReview);
        const existing = comments.map(c => `${c.user.name}: ${c.body}`).join('\n');
        if (existing) alert(existing);
        const body = prompt('Escreva seu comentário:'); if (!body?.trim()) return;
        await Api.commentReview(button.dataset.commentReview, body.trim());
        target.hidden = false; target.textContent = `Seu comentário: ${body.trim()}`; showToast('Comentário publicado.');
      }
      catch (error) { showToast(error.message); }
    }));
    reviewsEl.querySelectorAll('[data-edit-review]').forEach(button => button.addEventListener('click', async () => {
      const review = reviews.find(r => r.id === button.dataset.editReview); const body = prompt('Editar resenha', review?.body || '');
      if (body === null || !body.trim()) return;
      try { await Api.updateReview(review.id, body.trim()); location.reload(); } catch (error) { showToast(error.message); }
    }));
    reviewsEl.querySelectorAll('[data-delete-review]').forEach(button => button.addEventListener('click', async () => {
      if (!confirm('Excluir esta resenha?')) return;
      try { await Api.deleteReview(button.dataset.deleteReview); location.reload(); } catch (error) { showToast(error.message); }
    }));

    const form = document.getElementById('review-form');
    let pendingRating = 0;
    if (!loggedIn) form.hidden = true;
    else {
      buildRatingInput(document.getElementById('review-rating-input'), 0, value => { pendingRating = value; });
      form.addEventListener('submit', async e => {
        e.preventDefault();
        const body = document.getElementById('review-body').value.trim();
        if (!body || !pendingRating) { showToast('Escreva a resenha e escolha uma nota.'); return; }
        try {
          await Api.rateAlbum(album.id, pendingRating);
          await Api.createReview(album.id, body);
          showToast('Resenha publicada.'); location.reload();
        } catch (error) { showToast(error.message); }
      });
    }
    document.getElementById('side-artist-name').textContent = album.artist;
    document.getElementById('more-from-artist').innerHTML = (related.moreFromArtist || []).map(a => `<a href="album.html?id=${encodeURIComponent(a.id)}" class="cover" title="${escapeHTML(a.title)}"><img src="${escapeHTML(a.cover)}" alt="${escapeHTML(a.title)}"></a>`).join('') || '<p style="color:var(--text-muted);font-size:.85rem">Sem outros álbuns cadastrados.</p>';
    document.getElementById('also-heard').innerHTML = (related.sameGenre || []).slice(0, 4).map(a => `<li><a class="cover" href="album.html?id=${encodeURIComponent(a.id)}" style="width:42px;height:42px"><img src="${escapeHTML(a.cover)}" alt=""></a><div class="who">${escapeHTML(a.title)}<span>${escapeHTML(a.artist)}</span></div></li>`).join('');
    document.getElementById('add-list-btn')?.addEventListener('click', async () => {
      if (!loggedIn) { location.href = 'login.html'; return; }
      try {
        const { data: lists } = await Api.lists({ filter: 'mine' });
        if (!lists.length) { showToast('Crie uma lista antes de adicionar álbuns.'); location.href = 'lists.html'; return; }
        const choice = prompt(`Digite o número da lista para adicionar “${album.title}”:\n${lists.map((list, i) => `${i + 1}. ${list.title}`).join('\n')}`);
        const selected = lists[Number(choice) - 1];
        if (!selected) return;
        await Api.addListItem(selected.id, album.id);
        showToast('Álbum adicionado à lista.');
      } catch (error) { showToast(error.message); }
    });
  } catch (error) {
    page.innerHTML = `<div role="alert"><p>${escapeHTML(error.message || 'Não foi possível carregar o álbum.')}</p><a href="search.html">Voltar à busca</a></div>`;
  }
});

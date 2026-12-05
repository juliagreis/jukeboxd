/* Detalhe de faixa: avaliação, resenhas, favorito e diário usam a API. */
document.addEventListener('DOMContentLoaded', async () => {
  await (window.JukeboxdSessionReady || Promise.resolve(null));
  const head = document.getElementById('track-head');
  const id = qs('id');
  if (!id) { head.textContent = 'Faixa não informada.'; return; }

  try {
    const [{ data: track }, { data: reviews }] = await Promise.all([Api.track(id), Api.trackReviews(id)]);
    const loggedIn = Session.isLoggedIn;
    document.getElementById('page-title')?.replaceChildren(document.createTextNode(`${track.title} — Jukeboxd`));
    document.title = `${track.title} — Jukeboxd`;
    head.innerHTML = `<div class="detail-head__cover"><img src="${escapeHTML(track.album.cover)}" alt="Capa de ${escapeHTML(track.album.title)}"></div><div><p class="detail-head__kind">Faixa ${track.position || ''}</p><h1>${escapeHTML(track.title)}</h1><p class="detail-head__artist"><a href="album.html?id=${encodeURIComponent(track.albumId)}">${escapeHTML(track.album.title)}</a> · <a href="artist.html?id=${encodeURIComponent(track.album.artistId)}">${escapeHTML(track.album.artist)}</a></p><div class="detail-head__meta"><span class="pill">${escapeHTML(track.length || 'Duração indisponível')}</span><span class="pill">${escapeHTML(track.album.year || '')}</span></div><div class="detail-head__actions">${loggedIn ? `<div class="rate-box"><span class="rate-box__label">Avaliar:</span><span id="track-rating-input"></span><button class="btn btn--ghost btn--sm" id="clear-track-rating" type="button">Remover nota</button></div><button class="btn btn--ghost" id="favorite-track" type="button"></button><button class="btn btn--primary" id="log-track" type="button">Registrar escuta</button>` : '<a class="btn btn--primary" href="login.html">Entre para avaliar e registrar esta faixa</a>'}</div></div>`;
    document.getElementById('track-album').innerHTML = albumTileHTML(track.album);

    if (loggedIn) {
      buildRatingInput(document.getElementById('track-rating-input'), Number(track.userRating || 0) / 2, async (value) => {
        try { await Api.rateTrack(track.id, value); showToast('Avaliação salva.'); }
        catch (error) { showToast(error.message); }
      });
      document.getElementById('clear-track-rating').addEventListener('click', async () => {
        try { await Api.removeTrackRating(track.id); location.reload(); }
        catch (error) { showToast(error.message); }
      });
      const favoriteButton = document.getElementById('favorite-track');
      let favorite = Boolean(track.favorited);
      const paintFavorite = () => {
        favoriteButton.textContent = favorite ? '♥ Favoritada' : '♡ Favoritar';
        favoriteButton.classList.toggle('btn--primary', favorite);
        favoriteButton.classList.toggle('btn--ghost', !favorite);
      };
      paintFavorite();
      favoriteButton.addEventListener('click', async () => {
        favoriteButton.disabled = true;
        try { favorite ? await Api.unfavoriteTrack(track.id) : await Api.favoriteTrack(track.id); favorite = !favorite; paintFavorite(); }
        catch (error) { showToast(error.message); }
        finally { favoriteButton.disabled = false; }
      });
      document.getElementById('log-track').addEventListener('click', async () => {
        const note = prompt('Nota opcional sobre esta escuta:') || '';
        try { await Api.logTrackListen(track.id, new Date().toISOString().slice(0, 10), note); showToast('Faixa registrada no seu diário.'); }
        catch (error) { showToast(error.message); }
      });
    }

    const form = document.getElementById('track-review-form');
    if (loggedIn) {
      form.hidden = false;
      form.addEventListener('submit', async (event) => {
        event.preventDefault();
        const body = document.getElementById('track-review-body').value;
        const submit = form.querySelector('[type="submit"]');
        submit.disabled = true;
        try { await Api.createTrackReview(track.id, body); location.reload(); }
        catch (error) { showToast(error.message); }
        finally { submit.disabled = false; }
      });
    }
    const reviewsEl = document.getElementById('track-reviews');
    reviewsEl.innerHTML = reviews.length ? reviews.map((review) => `<article class="review"><div class="review__avatar"><img src="${escapeHTML(review.user?.avatar || '')}" alt="${escapeHTML(review.user?.name || 'Usuário')}"></div><div><div class="review__head"><strong>${escapeHTML(review.user?.name || 'Usuário')}</strong>${renderStars(Number(review.rating || 0))}<time>${new Date(review.date).toLocaleDateString('pt-BR')}</time></div><p class="review__body">${escapeHTML(review.body)}</p><div class="review__footer">${loggedIn ? `<button class="btn btn--ghost btn--sm" data-like-track-review="${escapeHTML(review.id)}" data-liked="${Boolean(review.liked)}" type="button">${review.liked ? '♥' : '♡'} ${Number(review.likesCount || 0)}</button><button class="btn btn--ghost btn--sm" data-comments-track-review="${escapeHTML(review.id)}" type="button">Comentários (${Number(review.commentsCount || 0)})</button>${review.userId === Session.user.id ? `<button class="btn btn--ghost btn--sm" data-edit-track-review="${escapeHTML(review.id)}" type="button">Editar</button><button class="btn btn--ghost btn--sm" data-delete-track-review="${escapeHTML(review.id)}" type="button">Excluir</button>` : ''}` : `<span>${Number(review.likesCount || 0)} curtidas · ${Number(review.commentsCount || 0)} comentários</span>`}</div><div data-track-comments="${escapeHTML(review.id)}" hidden></div></div></article>`).join('') : '<p style="color:var(--text-muted);padding:20px 0">Ainda não há resenhas para esta faixa.</p>';
    reviewsEl.querySelectorAll('[data-like-track-review]').forEach((button) => button.addEventListener('click', async () => {
      const liked = button.dataset.liked === 'true';
      try {
        const { data } = liked ? await Api.unlikeReview(button.dataset.likeTrackReview) : await Api.likeReview(button.dataset.likeTrackReview);
        button.dataset.liked = String(data.liked);
        button.textContent = `${data.liked ? '♥' : '♡'} ${data.likesCount}`;
      } catch (error) { showToast(error.message); }
    }));
    reviewsEl.querySelectorAll('[data-comments-track-review]').forEach((button) => button.addEventListener('click', async () => {
      const reviewId = button.dataset.commentsTrackReview;
      const panel = reviewsEl.querySelector(`[data-track-comments="${CSS.escape(reviewId)}"]`);
      panel.hidden = !panel.hidden;
      if (panel.hidden) return;
      try {
        const { data: comments } = await Api.reviewComments(reviewId);
        panel.innerHTML = `${comments.map((comment) => `<p><strong>${escapeHTML(comment.user.name)}:</strong> ${escapeHTML(comment.body)}</p>`).join('') || '<p>Sem comentários ainda.</p>'}<button class="btn btn--ghost btn--sm" data-add-track-comment="${escapeHTML(reviewId)}" type="button">Comentar</button>`;
        panel.querySelector('[data-add-track-comment]').addEventListener('click', async () => {
          const body = prompt('Escreva seu comentário:');
          if (!body) return;
          try { await Api.commentReview(reviewId, body); button.click(); button.click(); }
          catch (error) { showToast(error.message); }
        });
      } catch (error) { panel.innerHTML = `<p role="alert">${escapeHTML(error.message)}</p>`; }
    }));
    reviewsEl.querySelectorAll('[data-edit-track-review]').forEach((button) => button.addEventListener('click', async () => {
      const review = reviews.find((item) => item.id === button.dataset.editTrackReview);
      const body = prompt('Edite sua resenha:', review?.body || '');
      if (body === null) return;
      try { await Api.updateReview(review.id, body); location.reload(); }
      catch (error) { showToast(error.message); }
    }));
    reviewsEl.querySelectorAll('[data-delete-track-review]').forEach((button) => button.addEventListener('click', async () => {
      if (!confirm('Excluir sua resenha desta faixa?')) return;
      try { await Api.deleteReview(button.dataset.deleteTrackReview); location.reload(); }
      catch (error) { showToast(error.message); }
    }));
  } catch (error) {
    head.innerHTML = `<p role="alert">${escapeHTML(error.message || 'Não foi possível carregar a faixa.')}</p><a href="search.html?type=songs">Voltar à busca de faixas</a>`;
  }
});

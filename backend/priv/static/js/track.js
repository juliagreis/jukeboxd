/* Detalhe de faixa: avaliação, resenhas, favorito e diário usam a API. */
document.addEventListener('DOMContentLoaded', async () => {
  await (window.JukeboxdSessionReady || Promise.resolve(null));
  const head = document.getElementById('track-head');
  const id = qs('id');
  if (!id) { head.innerHTML = '<p role="alert">Faixa não informada. <a href="search.html?type=songs">Buscar faixas</a></p>'; return; }

  try {
    const [{ data: track }, { data: initialReviews }] = await Promise.all([Api.track(id), Api.trackReviews(id)]);
    const loggedIn = Session.isLoggedIn;
    const me = Session.user;
    let reviews = initialReviews;
    document.title = `${track.title} no Jukeboxd`;
    head.innerHTML = `<div class="detail-head__cover"><img src="${escapeHTML(track.album.cover)}" alt="Capa de ${escapeHTML(track.album.title)}"></div><div><p class="detail-head__kind">Faixa ${escapeHTML(track.position || '')}</p><h1>${escapeHTML(track.title)}</h1><p class="detail-head__artist"><a href="album.html?id=${encodeURIComponent(track.albumId)}">${escapeHTML(track.album.title)}</a>, <a href="artist.html?id=${encodeURIComponent(track.album.artistId)}">${escapeHTML(track.album.artist)}</a></p><div class="detail-head__meta"><span class="pill">${escapeHTML(track.length || 'Duração indisponível')}</span><span class="pill">${escapeHTML(track.album.year || '')}</span></div><div class="detail-head__actions">${loggedIn ? '<div class="rate-box"><span class="rate-box__label">Avaliar:</span><span id="track-rating-input"></span><button class="btn btn--ghost btn--sm" id="clear-track-rating" type="button" hidden>Remover nota</button></div><button class="btn btn--ghost" id="favorite-track" type="button"></button><button class="btn btn--primary" id="log-track" type="button">Registrar escuta</button>' : `<a class="btn btn--primary" href="login.html?next=${encodeURIComponent('track.html?id=' + track.id)}">Entre para avaliar e registrar esta faixa</a>`}</div></div>`;

    if (loggedIn) {
      const clearTrack = document.getElementById('clear-track-rating');
      clearTrack.hidden = !(Number(track.userRating) > 0);
      const rating = buildRatingInput(document.getElementById('track-rating-input'), Number(track.userRating || 0) / 2, async value => {
        try { await Api.rateTrack(track.id, value); clearTrack.hidden = false; showToast(`Avaliação salva: ${String(value).replace('.', ',')} de 5.`); }
        catch (error) { showToast(errorMessage(error, 'Não foi possível salvar a nota.'), 'error'); }
      }, 'Sua nota para esta faixa');
      document.getElementById('clear-track-rating').addEventListener('click', async event => {
        const button = event.currentTarget; button.disabled = true;
        try { await Api.removeTrackRating(track.id); rating.setValue(0); clearTrack.hidden = true; showToast('Nota removida.'); }
        catch (error) { showToast(errorMessage(error), 'error'); }
        finally { button.disabled = false; }
      });
      const favoriteButton = document.getElementById('favorite-track');
      let favorite = Boolean(track.favorited);
      const paintFavorite = () => {
        favoriteButton.innerHTML = `${icon('heart', { filled: favorite })} ${favorite ? 'Favoritada' : 'Favoritar'}`;
        favoriteButton.setAttribute('aria-pressed', String(favorite));
        favoriteButton.classList.toggle('btn--primary', favorite);
        favoriteButton.classList.toggle('btn--ghost', !favorite);
      };
      paintFavorite();
      favoriteButton.addEventListener('click', async () => {
        favoriteButton.disabled = true;
        try { favorite ? await Api.unfavoriteTrack(track.id) : await Api.favoriteTrack(track.id); favorite = !favorite; paintFavorite(); showToast(favorite ? 'Faixa favoritada.' : 'Faixa removida dos favoritos.'); }
        catch (error) { showToast(errorMessage(error), 'error'); }
        finally { favoriteButton.disabled = false; }
      });
      document.getElementById('log-track').addEventListener('click', async () => {
        await openDialog({
          title: 'Registrar escuta',
          description: `“${track.title}” entra no seu diário com a data de hoje.`,
          submitLabel: 'Registrar',
          fields: [{ name: 'note', label: 'Nota (opcional)', type: 'textarea', max: 500, rows: 3, hint: 'Até 500 caracteres.' }],
          onSubmit: async values => { await Api.logTrackListen(track.id, new Date().toISOString().slice(0, 10), values.note); showToast('Faixa registrada no seu diário.'); return true; },
        });
      });
    }

    /* ---- resenhas ---------------------------------------------------------- */
    const form = document.getElementById('track-review-form');
    const bodyInput = document.getElementById('track-review-body');
    const reviewsEl = document.getElementById('track-reviews');
    const heading = document.getElementById('track-reviews-heading');
    heading.tabIndex = -1;
    if (loggedIn) {
      form.hidden = false;
      form.noValidate = true;
      bodyInput.name = 'body';
      bodyInput.setAttribute('aria-required', 'true');
      form.addEventListener('submit', async event => {
        event.preventDefault();
        clearFormErrors(form);
        if (!validateInputs([{ input: bodyInput, required: true, requiredMessage: 'Escreva sua resenha.', min: 3, max: 5000 }])) return;
        const submit = form.querySelector('[type="submit"]');
        setBusy(submit, true, 'Publicando…');
        try {
          await Api.createTrackReview(track.id, bodyInput.value.trim());
          bodyInput.value = '';
          await reloadReviews();
          showToast('Resenha publicada.');
          heading.focus();
        } catch (error) { applyApiErrors(form, error); }
        finally { setBusy(submit, false); }
      });
    }

    function renderReviews() {
      reviewsEl.innerHTML = reviews.length ? reviews.map(review => {
        const name = escapeHTML(review.user?.name || 'Usuário');
        const mine = loggedIn && review.userId === me.id;
        return `<article class="review" id="review-${escapeHTML(review.id)}" data-review="${escapeHTML(review.id)}"><div class="review__avatar">${userLink(review.user, avatarHTML(review.user, 44))}</div><div><div class="review__head">${userLink(review.user)}${review.rating ? renderStars(Number(review.rating)) : ''}<time datetime="${escapeHTML(review.date)}">${new Date(review.date).toLocaleDateString('pt-BR')}</time></div><p class="review__body">${escapeHTML(review.body)}</p><div class="review__footer">${loggedIn
          ? `<button class="btn btn--ghost btn--sm" type="button" data-like-review aria-pressed="${Boolean(review.liked)}" aria-label="Curtir resenha de ${name}: ${plural(review.likesCount || 0, 'curtida')}"><span aria-hidden="true">${icon('heart', { filled: review.liked })}</span></button>${likersButtonHTML('review', review.id, review.likesCount)}<button class="btn btn--ghost btn--sm" type="button" data-toggle-comments aria-expanded="false" aria-controls="comments-${escapeHTML(review.id)}"><span>Comentários (<span data-comment-count>${Number(review.commentsCount || 0)}</span>)</span></button>${mine ? '<button class="btn btn--ghost btn--sm" type="button" data-edit-review>Editar<span class="sr-only"> sua resenha</span></button><button class="btn btn--ghost btn--sm" type="button" data-delete-review>Excluir<span class="sr-only"> sua resenha</span></button>' : ''}`
          : `${likersButtonHTML('review', review.id, review.likesCount) || `<span>${plural(0, 'curtida')}</span>`}<span>, ${plural(review.commentsCount || 0, 'comentário')}</span>`}</div><div id="comments-${escapeHTML(review.id)}" data-comments-for="${escapeHTML(review.id)}" hidden></div></div></article>`;
      }).join('') : '<p style="color:var(--text-muted);padding:20px 0">Ainda não há resenhas para esta faixa.</p>';
    }
    async function reloadReviews() { reviews = (await Api.trackReviews(track.id)).data; renderReviews(); }
    renderReviews();

    reviewsEl.addEventListener('click', async event => {
      const article = event.target.closest('[data-review]');
      if (!article) return;
      const reviewId = article.dataset.review;
      const review = reviews.find(item => String(item.id) === reviewId);
      if (event.target.closest('[data-like-review]')) {
        const button = event.target.closest('[data-like-review]');
        const liked = button.getAttribute('aria-pressed') === 'true';
        button.disabled = true;
        try {
          const { data } = liked ? await Api.unlikeReview(reviewId) : await Api.likeReview(reviewId);
          review.liked = data.liked; review.likesCount = data.likesCount;
          button.setAttribute('aria-pressed', String(data.liked));
          button.setAttribute('aria-label', `Curtir resenha de ${review.user?.name || 'Usuário'}: ${plural(data.likesCount, 'curtida')}`);
          button.firstElementChild.innerHTML = icon('heart', { filled: data.liked });
          updateLikersButton(button, 'review', reviewId, data.likesCount);
        } catch (error) { showToast(errorMessage(error), 'error'); }
        finally { button.disabled = false; }
      } else if (event.target.closest('[data-toggle-comments]')) {
        const button = event.target.closest('[data-toggle-comments]');
        const panel = article.querySelector('[data-comments-for]');
        const open = button.getAttribute('aria-expanded') !== 'true';
        button.setAttribute('aria-expanded', String(open));
        panel.hidden = !open;
        if (open) await renderComments(panel, reviewId, { loggedIn, onCount: total => { button.querySelector('[data-comment-count]').textContent = total; review.commentsCount = total; } });
      } else if (event.target.closest('[data-edit-review]')) {
        const edited = await openDialog({
          title: 'Editar resenha da faixa',
          submitLabel: 'Salvar resenha',
          fields: [{ name: 'body', label: 'Sua resenha', type: 'textarea', value: review.body, required: true, min: 3, max: 5000, rows: 6, requiredMessage: 'Escreva sua resenha.' }],
          onSubmit: values => Api.updateReview(reviewId, values.body),
        });
        if (!edited) return;
        await reloadReviews();
        document.querySelector(`#review-${CSS.escape(reviewId)} [data-edit-review]`)?.focus();
        showToast('Resenha atualizada.');
      } else if (event.target.closest('[data-delete-review]')) {
        const done = await confirmDialog({ title: 'Excluir sua resenha desta faixa?', message: 'A resenha e seus comentários deixarão de aparecer. Sua nota continua salva.', confirmLabel: 'Excluir resenha', danger: true, onConfirm: () => Api.deleteReview(reviewId) });
        if (!done) return;
        await reloadReviews();
        heading.focus();
        showToast('Resenha excluída.');
      }
    });
  } catch (error) {
    head.innerHTML = `<p role="alert">${escapeHTML(error.status === 404 ? 'Faixa não encontrada.' : errorMessage(error, 'Não foi possível carregar a faixa.'))}</p><a href="search.html?type=songs">Voltar à busca de faixas</a>`;
  }
});

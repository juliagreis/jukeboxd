/* Detalhe de faixa: avaliação, resenhas, favorito e diário usam a API. */
document.addEventListener('DOMContentLoaded', async () => {
  const head = document.getElementById('track-head');
  const id = qs('id');
  if (!id) { head.innerHTML = '<p role="alert">Faixa não informada. <a href="search.html?type=songs">Buscar faixas</a></p>'; return; }

  try {
    const [{ data: track }, { data: initialReviews }] = await Promise.all([Api.track(id), Api.trackReviews(id), window.JukeboxdSessionReady || null]);
    const loggedIn = Session.isLoggedIn;
    const me = Session.user;
    let reviews = initialReviews;
    document.title = `${track.title} no Jukeboxd`;
    head.innerHTML = `<div class="detail-head__cover"><img src="${escapeHTML(track.album.cover)}" alt="Capa de ${escapeHTML(track.album.title)}">
    </div>
    <div>
      <p class="detail-head__kind">Faixa ${escapeHTML(track.position || '')}</p>
      <h1>${escapeHTML(track.title)}</h1>
      <p class="detail-head__artist"><a href="album.html?id=${encodeURIComponent(track.albumId)}">${escapeHTML(track.album.title)}</a>, <a href="artist.html?id=${encodeURIComponent(track.album.artistId)}">${escapeHTML(track.album.artist)}</a></p>
      <div class="detail-head__meta"><span class="pill">${escapeHTML(track.length || 'Duração indisponível')}</span><span class="pill">${escapeHTML(track.album.year || '')}</span></div>
      <div class="detail-head__actions">${loggedIn ? `<div class="rate-box"><span class="rate-box__label">Avaliar:</span><span id="track-rating-input"></span>
        <button class="btn btn--ghost btn--sm" id="clear-track-rating" type="button" hidden>Remover nota</button></div>
        <button class="btn btn--ghost" id="favorite-track" type="button"></button>
        <button class="btn btn--primary" id="log-track" type="button">Registrar escuta</button>` : `
        <a class="btn btn--primary" href="login.html?next=${encodeURIComponent('track.html?id=' + track.id)}">Entre para avaliar e registrar esta faixa</a>`}</div>
    </div>`;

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
      reviewsEl.innerHTML = reviews.length
        ? reviews.map(review => reviewHTML(review, { loggedIn, mine: loggedIn && review.userId === me.id })).join('')
        : '<p class="empty-state">Ainda não há resenhas para esta faixa.</p>';
    }
    async function reloadReviews() { reviews = (await Api.trackReviews(track.id)).data; renderReviews(); }
    renderReviews();

    bindReviewActions(reviewsEl, {
      getReviews: () => reviews,
      reload: reloadReviews,
      loggedIn,
      editTitle: 'Editar resenha da faixa',
      deleteTitle: 'Excluir sua resenha desta faixa?',
      afterDelete: () => heading.focus()
    });
  } catch (error) {
    head.innerHTML = `<p role="alert">${escapeHTML(error.status === 404 ? 'Faixa não encontrada.' : errorMessage(error, 'Não foi possível carregar a faixa.'))}</p><a href="search.html?type=songs">Voltar à busca de faixas</a>`;
  }
});

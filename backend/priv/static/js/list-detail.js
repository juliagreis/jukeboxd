/* Detalhe de lista persistida: curtir, seguir, editar, excluir, remover e reordenar itens. */
document.addEventListener('DOMContentLoaded', async () => {
  const COVER_TYPES = ['image/png', 'image/jpeg', 'image/webp'];
  const id = qs('id');
  const head = document.getElementById('list-head');
  const grid = document.getElementById('list-grid');
  if (!id) { head.innerHTML = '<p role="alert">Lista não informada. <a href="lists.html">Ver listas</a></p>'; return; }
  head.innerHTML = '<p role="status">Carregando lista…</p>';

  // Região viva para anunciar movimentos de itens (setas ↑/↓ mantêm o foco no botão).
  const live = document.createElement('p');
  live.className = 'sr-only';
  live.setAttribute('role', 'status');
  grid.before(live);

  try {
    const [{ data: list }, user] = await Promise.all([Api.list(id), window.JukeboxdSessionReady || Promise.resolve(null)]);
    document.getElementById('page-title').textContent = `${list.title} no Jukeboxd`;
    document.title = `${list.title} no Jukeboxd`;
    const owner = list.user || {};
    const isOwner = Boolean(user && list.userId === user.id);
    let count = Number(list.likesCount || 0);
    let liked = Boolean(list.liked);
    let following = Boolean(list.following);

    function renderHead() {
      const coverBlock = list.cover || isOwner
        ? `<div class="list-detail-head__cover">
          <div class="list-detail-head__art">${listCoverHTML(list)}</div>${isOwner ? `<div class="list-detail-head__cover-actions">
            <input type="file" id="list-cover-upload" accept="image/png,image/jpeg,image/webp" hidden>
            <button class="btn btn--ghost btn--sm" id="change-cover" type="button">Trocar capa</button>${list.cover ? `
            <button class="btn btn--ghost btn--sm" id="remove-cover" type="button">Remover capa</button>` : ''}</div>` : ''}
        </div>`
        : '';
      head.innerHTML = `${coverBlock}<div class="list-detail-head__text">
        <p class="list-detail-head__eyebrow">Lista com <span id="items-count">${plural(list.items.length, 'álbum', 'álbuns')}</span></p>
        <h1>${escapeHTML(list.title)}</h1>${list.description ? `<p>${escapeHTML(list.description)}</p>` : ''}
        <div class="list-detail-head__by">${avatarHTML(owner, 28)}<span>por <a href="profile.html?handle=${encodeURIComponent((owner.handle || '').replace(/^@/, ''))}" class="link-accent">${escapeHTML(owner.name || 'Usuário')}</a></span>
          <button class="btn btn--ghost btn--sm" id="like-btn" type="button"></button>${user && !isOwner ? `
          <button class="btn btn--ghost btn--sm" id="follow-list" type="button"></button>` : ''}${isOwner ? `
          <button class="btn btn--ghost btn--sm" id="edit-list" type="button">Editar nome e descrição</button>
          <button class="btn btn--danger btn--sm" id="delete-list" type="button">Excluir lista</button>` : ''}</div>
      </div>`;
      paintLike();
      paintFollow();
      bindHead();
    }
    function paintLike() {
      const button = document.getElementById('like-btn');
      button.setAttribute('aria-pressed', String(liked));
      button.innerHTML = `<span aria-hidden="true">${icon('heart', { filled: liked })}</span><span class="sr-only">${liked ? 'Você curtiu; ativar para remover' : 'Curtir lista'}</span>`;
      updateLikersButton(button, 'list', list.id, count);
    }
    function paintFollow() {
      const button = document.getElementById('follow-list');
      if (!button) return;
      button.setAttribute('aria-pressed', String(following));
      button.textContent = following ? 'Seguindo lista' : 'Seguir lista';
    }
    function bindHead() {
      document.getElementById('like-btn').addEventListener('click', async event => {
        if (!user) { location.href = `login.html?next=${encodeURIComponent('list-detail.html?id=' + list.id)}`; return; }
        const button = event.currentTarget; button.disabled = true;
        try { liked ? await Api.unlikeList(list.id) : await Api.likeList(list.id); count += liked ? -1 : 1; liked = !liked; paintLike(); }
        catch (error) { showToast(errorMessage(error), 'error'); }
        finally { button.disabled = false; }
      });
      document.getElementById('follow-list')?.addEventListener('click', async event => {
        const button = event.currentTarget; button.disabled = true;
        try { following ? await Api.unfollowList(list.id) : await Api.followList(list.id); following = !following; paintFollow(); showToast(following ? 'Você segue esta lista.' : 'Você deixou de seguir a lista.'); }
        catch (error) { showToast(errorMessage(error), 'error'); }
        finally { button.disabled = false; }
      });
      const coverInput = document.getElementById('list-cover-upload');
      document.getElementById('change-cover')?.addEventListener('click', () => coverInput.click());
      coverInput?.addEventListener('change', async () => {
        const file = coverInput.files?.[0];
        coverInput.value = '';
        if (!file) return;
        if (!COVER_TYPES.includes(file.type)) { showToast('Formato não aceito. Envie uma imagem PNG, JPEG ou WebP.', 'error'); return; }
        if (file.size > 2_000_000) { showToast('A imagem passa de 2 MB. Escolha uma menor.', 'error'); return; }
        const button = document.getElementById('change-cover'); setBusy(button, true, 'Enviando…');
        try { list.cover = (await Api.uploadListCover(list.id, file)).data.cover; renderHead(); document.getElementById('change-cover')?.focus(); showToast('Capa atualizada.'); }
        catch (error) { setBusy(button, false); showToast(error.errors?.avatar?.join(' ') || errorMessage(error), 'error'); }
      });
      document.getElementById('remove-cover')?.addEventListener('click', async event => {
        event.currentTarget.disabled = true;
        try { await Api.removeListCover(list.id); list.cover = null; renderHead(); document.getElementById('change-cover')?.focus(); showToast('Capa removida.'); }
        catch (error) { event.currentTarget.disabled = false; showToast(errorMessage(error), 'error'); }
      });
      document.getElementById('edit-list')?.addEventListener('click', async () => {
        const result = await openDialog({
          title: 'Editar lista',
          submitLabel: 'Salvar alterações',
          fields: [
            { name: 'title', label: 'Nome da lista', value: list.title, required: true, min: 2, max: 160, requiredMessage: 'Dê um nome à lista.' },
            { name: 'description', label: 'Descrição', type: 'textarea', value: list.description || '', max: 1000, rows: 3 },
            { name: 'isPublic', label: 'Lista pública (visível para todas as pessoas)', type: 'checkbox', value: list.isPublic !== false },
          ],
          onSubmit: values => Api.updateList(list.id, { title: values.title, description: values.description, isPublic: values.isPublic !== false }),
        });
        if (!result) return;
        list.title = result.data?.title ?? list.title;
        list.description = result.data?.description ?? list.description;
        list.isPublic = result.data?.isPublic ?? list.isPublic;
        document.getElementById('page-title').textContent = `${list.title} no Jukeboxd`;
        document.title = `${list.title} no Jukeboxd`;
        renderHead();
        document.getElementById('edit-list')?.focus();
        showToast('Lista atualizada.');
      });
      document.getElementById('delete-list')?.addEventListener('click', () => confirmDialog({
        title: 'Excluir esta lista?',
        message: `“${list.title}” será excluída para sempre, junto com ${plural(list.items.length, 'item', 'itens')}. Esta ação não pode ser desfeita.`,
        confirmLabel: 'Excluir lista',
        danger: true,
        onConfirm: () => Api.deleteList(list.id),
      }).then(done => { if (done) location.href = 'lists.html'; }));
    }

    function renderItems(focusSelector) {
      document.getElementById('items-count').textContent = plural(list.items.length, 'álbum', 'álbuns');
      grid.innerHTML = list.items.length
        ? list.items.map((item, i) => `<div class="list-grid__item">
            <span class="list-grid__rank" aria-hidden="true">${i + 1}</span>
            ${albumTileHTML(item.album)}
            ${item.note ? `<p class="list-grid__note">${escapeHTML(item.note)}</p>` : ''}
            ${isOwner ? itemActionsHTML(item, i, list.items.length) : ''}
          </div>`).join('')
        : `<p>Esta lista ainda não tem álbuns.${isOwner ? ' Abra a página de um álbum e use “Adicionar a uma lista”.' : ''}</p>`;
      // Foca o primeiro seletor habilitado (ex.: o botão do item movido; se ele chegou ao fim, o botão oposto).
      const selectors = [].concat(focusSelector || []);
      for (const selector of selectors) {
        const target = grid.querySelector(`${selector}:not([disabled])`);
        if (target) { target.focus(); break; }
      }
    }

    grid.addEventListener('click', async event => {
      const move = event.target.closest('[data-move]');
      const remove = event.target.closest('[data-remove-item]');
      if (move) {
        const from = Number(move.dataset.index);
        const to = from + (move.dataset.move === 'up' ? -1 : 1);
        const previous = [...list.items];
        const moved = list.items[from];
        [list.items[from], list.items[to]] = [list.items[to], list.items[from]];
        renderItems([`[data-move="${move.dataset.move}"][data-index="${to}"]`, `[data-move="${move.dataset.move === 'up' ? 'down' : 'up'}"][data-index="${to}"]`]);
        try {
          await Api.reorderList(list.id, list.items.map(item => item.id));
          live.textContent = `${moved.album.title} agora está na posição ${to + 1} de ${list.items.length}.`;
        } catch (error) {
          list.items = previous;
          renderItems();
          showToast(errorMessage(error, 'Não foi possível reordenar a lista.'), 'error');
        }
      } else if (remove) {
        const item = list.items.find(entry => String(entry.id) === remove.dataset.removeItem);
        const done = await confirmDialog({
          title: 'Remover da lista?',
          message: `“${item?.album.title || 'Este álbum'}” será removido desta lista.`,
          confirmLabel: 'Remover',
          danger: true,
          onConfirm: () => Api.removeListItem(list.id, remove.dataset.removeItem),
        });
        if (!done) return;
        list.items = list.items.filter(entry => String(entry.id) !== remove.dataset.removeItem);
        renderItems('[data-remove-item]');
        live.textContent = 'Álbum removido da lista.';
        if (!list.items.length) document.getElementById('edit-list')?.focus();
      }
    });

    renderHead();
    renderItems();
  } catch (error) {
    head.innerHTML = `<p role="alert">${escapeHTML(error.status === 404 ? 'Lista não encontrada ou privada.' : errorMessage(error, 'Não foi possível carregar a lista.'))}</p><p><a href="lists.html">Voltar às listas</a></p>`;
  }
});

function itemActionsHTML(item, index, total) {
  const title = escapeHTML(item.album.title);
  return `<div class="list-grid__actions" role="group" aria-label="Ações para ${title}">
    <button class="btn btn--ghost btn--sm" type="button" data-move="up" data-index="${index}" aria-label="Mover ${title} para cima" ${index === 0 ? 'disabled' : ''}>${icon('up')}</button>
    <button class="btn btn--ghost btn--sm" type="button" data-move="down" data-index="${index}" aria-label="Mover ${title} para baixo" ${index === total - 1 ? 'disabled' : ''}>${icon('down')}</button>
    <button class="btn btn--ghost btn--sm" type="button" data-remove-item="${escapeHTML(item.id)}" aria-label="Remover ${title} da lista">Remover</button>
  </div>`;
}

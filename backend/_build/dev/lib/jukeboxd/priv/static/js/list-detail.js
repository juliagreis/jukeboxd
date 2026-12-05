/* Detalhe de lista persistida. */
document.addEventListener('DOMContentLoaded', async () => {
  const id = qs('id');
  const head = document.getElementById('list-head');
  const grid = document.getElementById('list-grid');
  if (!id) { head.textContent = 'Lista não informada.'; return; }
  head.innerHTML = '<p role="status">Carregando lista…</p>';
  try {
    const [{ data: list }, user] = await Promise.all([Api.list(id), window.JukeboxdSessionReady || Promise.resolve(null)]);
    document.getElementById('page-title').textContent = `${list.title} — Jukeboxd`;
    const owner = list.user || {};
    const isOwner = user && list.userId === user.id;
    head.innerHTML = `<p class="list-detail-head__eyebrow">Lista · ${list.items.length} álbuns</p><h1>${escapeHTML(list.title)}</h1>${list.description ? `<p>${escapeHTML(list.description)}</p>` : ''}<div class="list-detail-head__by"><img src="${escapeHTML(owner.avatar || '')}" alt="${escapeHTML(owner.name || 'Autor')}"><span>por <a href="profile.html?handle=${encodeURIComponent(owner.handle || '')}" style="color:var(--amber)">${escapeHTML(owner.name || 'Usuário')}</a></span><button class="btn btn--ghost btn--sm" id="like-btn" type="button">♥ <span id="like-count">${Number(list.likesCount || 0)}</span></button>${user && !isOwner ? `<button class="btn btn--ghost btn--sm" id="follow-list" type="button">${list.following ? 'Seguindo lista' : 'Seguir lista'}</button>` : ''}${isOwner ? '<button class="btn btn--ghost btn--sm" id="edit-list" type="button">Editar</button><button class="btn btn--ghost btn--sm" id="delete-list" type="button">Excluir lista</button>' : ''}</div>`;
    let count = Number(list.likesCount || 0);
    let liked = Boolean(list.liked);
    const likeButton = document.getElementById('like-btn');
    const paintLike = () => { likeButton.innerHTML = `${liked ? '♥' : '♡'} <span id="like-count">${count}</span>`; };
    paintLike();
    likeButton.addEventListener('click', async () => {
      if (!user) { location.href = 'login.html'; return; }
      try { liked ? await Api.unlikeList(list.id) : await Api.likeList(list.id); count += liked ? -1 : 1; liked = !liked; paintLike(); }
      catch (error) { showToast(error.message); }
    });
    document.getElementById('delete-list')?.addEventListener('click', async () => {
      if (!confirm('Excluir esta lista?')) return;
      try { await Api.deleteList(list.id); location.href = 'lists.html'; } catch (error) { showToast(error.message); }
    });
    grid.innerHTML = list.items.length ? list.items.map((item, i) => `<div class="list-grid__item"><span class="list-grid__rank">${i + 1}</span>${albumTileHTML(item.album)}${isOwner ? `<div><button class="btn btn--ghost btn--sm" data-move="up" data-index="${i}" ${i === 0 ? 'disabled' : ''}>↑</button><button class="btn btn--ghost btn--sm" data-move="down" data-index="${i}" ${i === list.items.length - 1 ? 'disabled' : ''}>↓</button><button class="btn btn--ghost btn--sm" data-remove-item="${escapeHTML(item.id)}">Remover</button></div>` : ''}</div>`).join('') : '<p>Esta lista ainda não tem álbuns.</p>';
    grid.querySelectorAll('[data-remove-item]').forEach(button => button.addEventListener('click', async () => {
      try { await Api.removeListItem(list.id, button.dataset.removeItem); location.reload(); } catch (error) { showToast(error.message); }
    }));
    grid.querySelectorAll('[data-move]').forEach(button => button.addEventListener('click', async () => {
      const from = Number(button.dataset.index); const to = from + (button.dataset.move === 'up' ? -1 : 1);
      const ids = list.items.map(item => item.id); [ids[from], ids[to]] = [ids[to], ids[from]];
      try { await Api.reorderList(list.id, ids); location.reload(); } catch (error) { showToast(error.message); }
    }));
    document.getElementById('follow-list')?.addEventListener('click', async e => {
      const button = e.currentTarget; const active = button.textContent.includes('Seguindo');
      try { active ? await Api.unfollowList(list.id) : await Api.followList(list.id); button.textContent = active ? 'Seguir lista' : 'Seguindo lista'; }
      catch (error) { showToast(error.message); }
    });
    document.getElementById('edit-list')?.addEventListener('click', async () => {
      const title = prompt('Nome da lista', list.title); if (title === null) return;
      const description = prompt('Descrição', list.description || ''); if (description === null) return;
      try { await Api.updateList(list.id, { title, description }); location.reload(); } catch (error) { showToast(error.message); }
    });
  } catch (error) { head.innerHTML = `<p role="alert">${escapeHTML(error.message || 'Não foi possível carregar a lista.')}</p><a href="lists.html">Voltar às listas</a>`; }
});

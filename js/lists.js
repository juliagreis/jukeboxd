/* Listas da comunidade — dados persistidos no Phoenix. */
document.addEventListener('DOMContentLoaded', async () => {
  const grid = document.getElementById('lists-grid');
  const tabs = document.querySelectorAll('.search-tabs button');
  const newBtn = document.getElementById('new-list-btn');
  let filter = 'all';
  let me = null;
  await (window.JukeboxdSessionReady || Promise.resolve(null)).then(user => { me = user; });
  if (newBtn) newBtn.hidden = !me;
  const setError = error => { grid.innerHTML = `<p role="alert">${escapeHTML(error.message || 'Não foi possível carregar as listas.')} <button class="btn btn--ghost" id="retry-lists">Tentar novamente</button></p>`; document.getElementById('retry-lists')?.addEventListener('click', load); };

  async function load() {
    grid.innerHTML = '<p role="status">Carregando listas…</p>';
    try {
      const { data } = await Api.lists({ filter });
      const lists = filter === 'mine' ? data.filter(l => l.userId === me?.id) : data;
      grid.innerHTML = lists.length ? lists.map(l => `<a class="card list-card" href="list-detail.html?id=${encodeURIComponent(l.id)}"><div class="list-card__covers"><span class="cover-placeholder">♫</span></div><div class="list-card__title">${escapeHTML(l.title)}</div><div class="list-card__meta"><span>${Number(l.itemsCount || 0)} álbuns</span><span>♥ ${Number(l.likesCount || 0)}</span></div></a>`).join('') : `<p>${filter === 'mine' ? 'Você ainda não tem listas.' : 'Nenhuma lista pública encontrada.'}</p>`;
    } catch (error) { setError(error); }
  }
  tabs.forEach(btn => btn.addEventListener('click', () => {
    tabs.forEach(b => { b.classList.remove('is-active'); b.setAttribute('aria-selected', 'false'); });
    btn.classList.add('is-active'); btn.setAttribute('aria-selected', 'true'); filter = btn.dataset.filter; load();
  }));
  newBtn?.addEventListener('click', async () => {
    if (!me) { location.href = 'login.html?next=lists.html'; return; }
    const title = prompt('Nome da nova lista:'); if (!title?.trim()) return;
    const description = prompt('Descrição (opcional):') || '';
    try { const { data } = await Api.createList({ title: title.trim(), description, isPublic: true }); location.href = `list-detail.html?id=${encodeURIComponent(data.id)}`; }
    catch (error) { showToast(error.message); }
  });
  load();
});

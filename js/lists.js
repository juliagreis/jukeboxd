/* Listas da comunidade — dados persistidos no Phoenix. */
document.addEventListener('DOMContentLoaded', async () => {
  const grid = document.getElementById('lists-grid');
  const tablist = document.querySelector('.search-tabs[role="tablist"]');
  const newBtn = document.getElementById('new-list-btn');
  let filter = 'all';
  let requestId = 0;
  const me = await (window.JukeboxdSessionReady || Promise.resolve(null));
  if (newBtn) newBtn.hidden = !me;

  grid.id = grid.id || 'lists-grid';
  grid.setAttribute('aria-live', 'polite');

  function setError(error) {
    grid.innerHTML = `<p role="alert">${escapeHTML(errorMessage(error, 'Não foi possível carregar as listas.'))} <button class="btn btn--ghost btn--sm" id="retry-lists" type="button">Tentar novamente</button></p>`;
    document.getElementById('retry-lists')?.addEventListener('click', load);
  }

  async function load() {
    const id = ++requestId;
    if (filter === 'mine' && !me) {
      grid.innerHTML = '<p>Entre para ver as suas listas. <a href="login.html?next=lists.html">Entrar</a></p>';
      return;
    }
    grid.setAttribute('aria-busy', 'true');
    grid.innerHTML = '<p role="status">Carregando listas…</p>';
    try {
      const { data } = await Api.lists({ filter });
      if (id !== requestId) return;
      const lists = filter === 'mine' ? data.filter(l => l.userId === me?.id) : data;
      grid.innerHTML = lists.length
        ? lists.map(l => `<a class="card list-card" href="list-detail.html?id=${encodeURIComponent(l.id)}"><div class="list-card__covers"><span class="cover-placeholder" aria-hidden="true">${icon('music')}</span></div><div class="list-card__title">${escapeHTML(l.title)}</div><div class="list-card__meta"><span>${Number(l.itemsCount || 0)} álbuns</span><span>${icon('heart')} ${Number(l.likesCount || 0)}<span class="sr-only"> curtidas</span></span></div></a>`).join('')
        : `<p>${filter === 'mine' ? 'Você ainda não tem listas. Use “Nova lista” para criar a primeira.' : 'Nenhuma lista pública encontrada.'}</p>`;
    } catch (error) { if (id === requestId) setError(error); }
    finally { if (id === requestId) grid.removeAttribute('aria-busy'); }
  }

  if (tablist) setupTabs(tablist, { region: grid, onChange: tab => { filter = tab.dataset.filter; load(); } });

  newBtn?.addEventListener('click', async () => {
    if (!me) { location.href = 'login.html?next=lists.html'; return; }
    const created = await openDialog({
      title: 'Nova lista',
      submitLabel: 'Criar lista',
      fields: [
        { name: 'title', label: 'Nome da lista', required: true, min: 2, max: 160, requiredMessage: 'Dê um nome à lista.' },
        { name: 'description', label: 'Descrição (opcional)', type: 'textarea', max: 1000, rows: 3 },
        { name: 'isPublic', label: 'Lista pública (visível para todas as pessoas)', type: 'checkbox', value: true },
      ],
      onSubmit: values => Api.createList({ title: values.title, description: values.description, isPublic: values.isPublic !== false }),
    });
    if (created) location.href = `list-detail.html?id=${encodeURIComponent(created.data.id)}`;
  });
  load();
});

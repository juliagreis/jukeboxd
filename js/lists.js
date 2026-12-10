/* Listas da comunidade, com dados persistidos no Phoenix. */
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
    if ((filter === 'mine' || filter === 'following') && !me) {
      grid.innerHTML = loginGateHTML('lists.html', filter === 'mine' ? 'Entre para ver e montar as suas listas.' : 'Entre para ver as listas que você segue.');
      return;
    }
    grid.setAttribute('aria-busy', 'true');
    grid.innerHTML = '<p role="status">Carregando listas…</p>';
    try {
      await Api.swr(() => Api.lists({ filter }), ({ data }) => {
      if (id !== requestId) return;
      const lists = filter === 'mine' ? data.filter(l => l.userId === me?.id) : data;
      grid.innerHTML = lists.length
        ? lists.map(listCardHTML).join('')
        : `<p>${{ mine: 'Você ainda não tem listas. Use “Nova lista” para criar a primeira.', following: 'Você ainda não segue nenhuma lista.' }[filter] || 'Nenhuma lista pública encontrada.'}</p>`;
      });
    } catch (error) { if (id === requestId) setError(error); }
    finally { if (id === requestId) grid.removeAttribute('aria-busy'); }
  }

  if (tablist) setupTabs(tablist, { region: grid, onChange: tab => { filter = tab.dataset.filter; load(); } });

  newBtn?.addEventListener('click', async () => {
    if (!me) { location.href = 'login.html?next=lists.html'; return; }
    await openNewListDialog();
  });
  load();
});

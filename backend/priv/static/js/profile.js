/* Perfis públicos e próprio perfil. */
document.addEventListener('DOMContentLoaded', async () => {
  const head = document.getElementById('profile-head');
  const params = new URLSearchParams(location.search);
  await (window.JukeboxdSessionReady || Promise.resolve(null));
  let me = Session.user;
  const handle = params.get('handle') || (params.get('id') ? '' : me?.handle);
  if (!handle) { head.innerHTML = '<p role="alert">Perfil não encontrado. <a href="index.html">Voltar ao início</a></p>'; return; }
  head.innerHTML = '<p role="status">Carregando perfil…</p>';
  try {
    const [{ data: user }, diary, reviews, favorites, lists, followers, following] = await Promise.all([
      Api.user(handle), Api.userDiary(handle), Api.userReviews(handle), Api.userFavorites(handle), Api.userLists(handle),
      Api.userFollowers(handle), Api.userFollowing(handle)
    ]);
    const isMe = me && me.id === user.id;
    document.getElementById('page-title').textContent = `${user.name} — Jukeboxd`;
    head.innerHTML = `<div class="profile-head__avatar"><img src="${escapeHTML(user.avatar || '')}" alt="${escapeHTML(user.name)}"></div><div><h1>${escapeHTML(user.name)}</h1><p class="profile-head__handle">${escapeHTML(user.handle)} · membro desde ${user.joined || ''}</p>${user.bio ? `<p class="profile-head__bio">${escapeHTML(user.bio)}</p>` : ''}<div class="profile-head__stats"><div><strong>${user.counts?.diary ?? diary.data.length}</strong>escutas</div><div><strong>${lists.data.length}</strong>listas</div><div><strong id="follower-count">${user.counts?.followers ?? followers.data.length}</strong>seguidores</div><div><strong>${user.counts?.following ?? following.data.length}</strong>seguindo</div></div></div><div>${isMe ? '<button class="btn btn--ghost" id="edit-profile">Editar perfil</button> <label class="btn btn--ghost">Trocar avatar<input id="avatar-upload" type="file" accept="image/png,image/jpeg,image/webp" hidden></label> <a class="btn btn--ghost" href="stats.html">Ver estatísticas</a>' : me ? `<button class="btn ${user.following ? 'btn--ghost' : 'btn--primary'}" id="follow-btn" type="button">${user.following ? 'Seguindo' : 'Seguir'}</button>` : '<a class="btn btn--primary" href="login.html">Entrar para seguir</a>'}</div>`;

    const connections = document.createElement('section');
    connections.className = 'profile-connections';
    connections.innerHTML = `
      <details><summary>Seguidores (${followers.data.length})</summary>${peopleList(followers.data)}</details>
      <details><summary>Seguindo (${following.data.length})</summary>${peopleList(following.data)}</details>`;
    head.insertAdjacentElement('afterend', connections);

    document.getElementById('diary-panel').innerHTML = diary.data.length ? diary.data.map(d => `<a class="diary-row" href="${d.trackId ? `track.html?id=${encodeURIComponent(d.trackId)}` : `album.html?id=${encodeURIComponent(d.albumId)}`}"><time>${new Date(`${d.date}T12:00:00`).toLocaleDateString('pt-BR')}</time><span class="cover"><img src="${escapeHTML(d.album.cover)}" alt=""></span><span>${escapeHTML(d.track?.title || d.album.title)} <span style="color:var(--text-muted)">— ${escapeHTML(d.album.artist)} · ${escapeHTML(d.album.title)}</span></span>${d.rating ? renderStars(Number(d.rating)) : ''}</a>`).join('') : '<p>Nenhuma escuta registrada.</p>';
    document.getElementById('reviews-panel').innerHTML = reviews.data.length ? reviews.data.map(r => { const isTrack = Boolean(r.trackId); const title = isTrack ? r.track.title : r.album.title; const href = isTrack ? `track.html?id=${encodeURIComponent(r.trackId)}` : `album.html?id=${encodeURIComponent(r.albumId)}`; return `<article class="review"><strong>${escapeHTML(title)}</strong>${renderStars(Number(r.rating || 0))}<p class="review__body">${escapeHTML(r.body)}</p><a href="${href}">Ver ${isTrack ? 'faixa' : 'álbum'}</a></article>`; }).join('') : '<p>Nenhuma resenha publicada.</p>';
    document.getElementById('favorites-panel').innerHTML = favorites.data.length ? favorites.data.map(albumTileHTML).join('') : '<p>Nenhum álbum favoritado.</p>';
    document.getElementById('lists-panel').innerHTML = lists.data.length ? lists.data.map(l => `<a class="card list-card" href="list-detail.html?id=${encodeURIComponent(l.id)}"><div class="list-card__covers"></div><div class="list-card__title">${escapeHTML(l.title)}</div><div class="list-card__meta">${Number(l.itemsCount || 0)} álbuns · ♥ ${Number(l.likesCount || 0)}</div></a>`).join('') : '<p>Nenhuma lista criada.</p>';

    document.getElementById('follow-btn')?.addEventListener('click', async e => {
      const button = e.currentTarget; button.disabled = true;
      try { if (user.following) { await Api.unfollowUser(user.handle); user.following = false; } else { await Api.followUser(user.handle); user.following = true; } document.getElementById('follower-count').textContent = Number(user.counts.followers) + (user.following ? 1 : -1); user.counts.followers += user.following ? 1 : -1; button.textContent = user.following ? 'Seguindo' : 'Seguir'; button.classList.toggle('btn--primary', !user.following); button.classList.toggle('btn--ghost', user.following); }
      catch (error) { showToast(error.message); } finally { button.disabled = false; }
    });
    document.getElementById('edit-profile')?.addEventListener('click', async () => {
      const name = prompt('Nome', user.name); if (name === null) return;
      const handle = prompt('Usuário (sem @)', user.handle.replace(/^@/, '')); if (handle === null) return;
      const bio = prompt('Bio', user.bio || ''); if (bio === null) return;
      try { await Api.updateProfile({ name, handle: handle.replace(/^@/, ''), bio }); location.reload(); } catch (error) { showToast(error.message); }
    });
    document.getElementById('avatar-upload')?.addEventListener('change', async e => {
      const file = e.currentTarget.files?.[0]; if (!file) return;
      if (file.size > 2_000_000) { showToast('A imagem deve ter no máximo 2 MB.'); return; }
      e.currentTarget.disabled = true;
      try { await Api.uploadAvatar(file); location.reload(); }
      catch (error) { showToast(error.errors?.avatar?.join(' ') || error.message); e.currentTarget.disabled = false; }
    });
  } catch (error) { head.innerHTML = `<p role="alert">${escapeHTML(error.message || 'Não foi possível carregar o perfil.')}</p>`; }

  function peopleList(people) {
    return people.length
      ? `<ul>${people.map(person => `<li><a href="profile.html?handle=${encodeURIComponent(person.handle)}">${escapeHTML(person.name)} <span>${escapeHTML(person.handle)}</span></a></li>`).join('')}</ul>`
      : '<p>Ninguém por aqui ainda.</p>';
  }
});

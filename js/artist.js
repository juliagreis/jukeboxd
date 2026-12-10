document.addEventListener('DOMContentLoaded', async () => {
  const head = document.getElementById('artist-head');
  const id = qs('id');
  if (!id) { head.textContent = 'Artista não informado.'; return; }
  try {
    const { data: artist } = await Api.artist(id);
    document.title = `${artist.name} no Jukeboxd`;
    head.innerHTML = `<div class="profile-head__avatar"><img src="${escapeHTML(artist.image)}" alt="${escapeHTML(artist.name)}"></div><div><h1>${escapeHTML(artist.name)}</h1><p>${plural(artist.albums.length, 'álbum', 'álbuns')} no catálogo</p></div>`;
    document.getElementById('artist-albums').innerHTML = artist.albums.length ? artist.albums.map(albumTileHTML).join('') : '<p>Nenhum álbum cadastrado para este artista.</p>';
  } catch (error) { head.innerHTML = `<p role="alert">${escapeHTML(error.message || 'Não foi possível carregar o artista.')}</p>`; }
});

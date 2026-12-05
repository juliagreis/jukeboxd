/* ==========================================================================
   Jukeboxd — main.js
   Shared behaviour + render helpers loaded on every page (after api.js).
   ========================================================================== */

/* ---- mobile nav toggle ------------------------------------------------ */
window.JukeboxdSessionReady = Promise.resolve(null);
document.addEventListener('DOMContentLoaded', () => {
  const toggle = document.querySelector('.nav__toggle');
  const links = document.querySelector('.nav__links');
  if (toggle && links) {
    toggle.addEventListener('click', () => {
      const open = links.classList.toggle('is-open');
      toggle.setAttribute('aria-expanded', String(open));
    });
  }

  // A sessão é a fonte de verdade; o mock continua apenas nas telas ainda não migradas.
  if (window.Api) {
    window.JukeboxdSessionReady = Api.me().then(({ user }) => {
      Session.save(user);
      document.querySelectorAll('[data-current-user-name]').forEach(el => { el.textContent = user.name; });
      document.querySelectorAll('[data-current-user-initial]').forEach(el => { el.textContent = user.name.charAt(0); });
      document.querySelectorAll('[data-auth-visitor]').forEach(el => { el.hidden = true; });
      document.querySelectorAll('[data-auth-user]').forEach(el => { el.hidden = false; });
      return user;
    }).catch(() => {
      document.querySelectorAll('[data-auth-user]').forEach(el => { el.hidden = true; });
      document.querySelectorAll('[data-auth-visitor]').forEach(el => { el.hidden = false; });
      return null;
    });
    document.querySelectorAll('[data-logout]').forEach(button => button.addEventListener('click', async () => { await Api.logout(); location.href = 'index.html'; }));
  }

});

/* ---- toast -------------------------------------------------------------
   showToast('Adicionado aos favoritos') */
let toastTimer = null;

function escapeHTML(value) {
  const node = document.createElement('span');
  node.textContent = value == null ? '' : String(value);
  return node.innerHTML;
}
function showToast(message) {
  let el = document.querySelector('.toast');
  if (!el) {
    el = document.createElement('div');
    el.className = 'toast';
    el.setAttribute('role', 'status');
    el.setAttribute('aria-live', 'polite');
    document.body.appendChild(el);
  }
  el.textContent = message;
  el.classList.add('is-visible');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => el.classList.remove('is-visible'), 2400);
}

/* ---- star icon svg ------------------------------------------------------ */
function starSVG(fillPct) {
  // fillPct: 0-100, used for the clip of a single star
  const id = 'sg' + Math.random().toString(36).slice(2, 9);
  return `<svg viewBox="0 0 20 20" aria-hidden="true">
    <defs><clipPath id="${id}"><rect x="0" y="0" width="${fillPct / 5}" height="20"/></clipPath></defs>
    <path d="M10 1.5l2.6 5.4 5.9.7-4.3 4.1 1.1 5.9L10 14.8l-5.3 2.8 1.1-5.9L1.5 7.6l5.9-.7z"
      fill="none" stroke="currentColor" stroke-width="1" opacity=".35"/>
    <path d="M10 1.5l2.6 5.4 5.9.7-4.3 4.1 1.1 5.9L10 14.8l-5.3 2.8 1.1-5.9L1.5 7.6l5.9-.7z"
      fill="currentColor" clip-path="url(#${id})"/>
  </svg>`;
}

/** renderStars(4.5) -> HTML markup of 5 stars, partially filled */
function renderStars(rating) {
  const stars = [];
  for (let i = 0; i < 5; i++) {
    const pct = Math.max(0, Math.min(100, (rating - i) * 100));
    stars.push(starSVG(pct));
  }
  return `<span class="stars" aria-label="${rating.toFixed(1)} de 5 estrelas">${stars.join('')}</span>`;
}

/* ---- interactive rating input --------------------------------------------
   buildRatingInput(container, initial, onChange) */
function buildRatingInput(container, initial = 0, onChange = () => {}) {
  container.classList.add('rating-input');
  container.innerHTML = '';
  let current = initial;
  const buttons = [];
  for (let i = 1; i <= 5; i++) {
    const b = document.createElement('button');
    b.type = 'button';
    b.setAttribute('aria-label', `Avaliar com até ${i} estrela${i > 1 ? 's' : ''}; clique na metade esquerda para ${i - 0.5}`);
    b.innerHTML = `<svg viewBox="0 0 20 20"><path d="M10 1.5l2.6 5.4 5.9.7-4.3 4.1 1.1 5.9L10 14.8l-5.3 2.8 1.1-5.9L1.5 7.6l5.9-.7z" fill="currentColor"/></svg>`;
    b.addEventListener('click', event => {
      const bounds = b.getBoundingClientRect();
      current = Math.max(0.5, i - (event.clientX < bounds.left + bounds.width / 2 ? 0.5 : 0));
      paint();
      onChange(current);
      showToast(`Nota registrada: ${current.toFixed(1)} de 5`);
    });
    container.appendChild(b);
    buttons.push(b);
  }
  function paint() {
    buttons.forEach((b, idx) => {
      const value = idx + 1;
      b.classList.toggle('is-on', current >= value);
      b.classList.toggle('is-half', current >= value - 0.5 && current < value);
    });
  }
  paint();
}

/* ---- card builders -------------------------------------------------- */
function albumTileHTML(album) {
  const safeId = encodeURIComponent(String(album.id));
  const fallback = `https://picsum.photos/seed/album-${safeId}/500/500`;
  return `
  <a class="album-tile" href="album.html?id=${safeId}">
    <div class="cover"><img src="${escapeHTML(encodeURI(album.cover || fallback))}" alt="Capa do álbum ${escapeHTML(album.title)}" loading="lazy" onerror="this.onerror=null;this.src='${fallback}'"></div>
    <div class="album-tile__title">${escapeHTML(album.title)}</div>
    <div class="album-tile__artist">${escapeHTML(album.artist)}</div>
    ${album.recommendationReason ? `<div class="album-tile__reason">${escapeHTML(album.recommendationReason)}</div>` : ''}
  </a>`;
}

function qs(name) {
  return new URLSearchParams(window.location.search).get(name);
}

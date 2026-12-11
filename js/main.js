/* ==========================================================================
   Jukeboxd: main.js
   Comportamento compartilhado carregado em todas as páginas (depois de api.js):
   navegação, sessão, toast, estrelas, erros por campo, diálogos acessíveis,
   abas (ARIA) e comentários.
   ========================================================================== */

window.JukeboxdSessionReady = Promise.resolve(null);

/* ---- menu mobile + sessão ---------------------------------------------- */
document.addEventListener('DOMContentLoaded', () => {
  // pré-busca o HTML (só o arquivo, nenhuma chamada à API) quando o ponteiro chega num link interno
  const prefetched = new Set();
  const prefetch = event => {
    const a = event.target.closest?.('a[href]');
    if (!a || a.origin !== location.origin || !/\.html$/.test(a.pathname) || a.pathname === location.pathname || prefetched.has(a.pathname)) return;
    prefetched.add(a.pathname);
    const link = document.createElement('link');
    link.rel = 'prefetch';
    link.href = a.pathname;
    document.head.append(link);
  };
  document.addEventListener('pointerover', prefetch, { passive: true });
  document.addEventListener('focusin', prefetch);
  const toggle = document.querySelector('.nav__toggle');
  const links = document.querySelector('.nav__links');
  if (toggle && links) {
    if (!links.id) links.id = 'nav-links';
    toggle.setAttribute('aria-controls', links.id);
    const setOpen = open => {
      links.classList.toggle('is-open', open);
      toggle.setAttribute('aria-expanded', String(open));
      toggle.setAttribute('aria-label', open ? 'Fechar menu' : 'Abrir menu');
    };
    toggle.addEventListener('click', () => setOpen(!links.classList.contains('is-open')));
    document.addEventListener('keydown', event => {
      if (event.key === 'Escape' && links.classList.contains('is-open')) { setOpen(false); toggle.focus(); }
    });
  }

  // Marca o link da página atual para leitores de tela e para o estilo.
  const here = location.pathname.split('/').pop() || 'index.html';
  document.querySelectorAll('.nav__links a').forEach(link => {
    if (link.getAttribute('href') === here) { link.classList.add('is-active'); link.setAttribute('aria-current', 'page'); }
  });

  // A sessão (cookie HttpOnly) é a fonte de verdade; as telas esperam esta promessa.
  if (window.Api) {
    window.JukeboxdSessionReady = Api.me().then(({ user, unreadNotifications, spotify }) => {
      if (!user) throw new Error('visitante');
      Session.save(user);
      Session.meta = { unread: unreadNotifications || 0, spotify };
      rememberLogin(true);
      document.querySelectorAll('[data-current-user-name]').forEach(el => { el.textContent = user.name; });
      // foto de perfil no cabeçalho (sem foto, a inicial colorida)
      document.querySelectorAll('[data-current-user-initial]').forEach(el => { el.innerHTML = avatarHTML(user, 34); });
      document.querySelectorAll('[data-auth-visitor]').forEach(el => { el.hidden = true; });
      document.querySelectorAll('[data-auth-user]').forEach(el => { el.hidden = false; });
      return user;
    }).catch(() => {
      Session.clear();
      rememberLogin(false);
      document.querySelectorAll('[data-auth-user]').forEach(el => { el.hidden = true; });
      document.querySelectorAll('[data-auth-visitor]').forEach(el => { el.hidden = false; });
      return null;
    });
    document.querySelectorAll('[data-logout]').forEach(button => button.addEventListener('click', async () => {
      button.disabled = true;
      try { await Api.logout(); rememberLogin(false); location.href = 'index.html'; }
      catch (error) { button.disabled = false; showToast(errorMessage(error, 'Não foi possível sair. Tente novamente.'), 'error'); }
    }));
    window.JukeboxdSessionReady.then(user => { if (user) setupBell(); });
  }
});

/* Lembra (sem dado pessoal) se a última visita estava logada, para o <head> esconder
   o conteúdo de visitante antes da primeira pintura e a tela não piscar. */
function rememberLogin(logged) {
  try { logged ? localStorage.setItem('jukeboxd:logado', '1') : localStorage.removeItem('jukeboxd:logado'); } catch (e) { /* modo privado */ }
  document.documentElement.classList.toggle('is-logged', logged);
}

const rtf = new Intl.RelativeTimeFormat('pt-BR', { numeric: 'auto' });

function relativeTime(iso) {
  const seconds = Math.round((new Date(iso) - Date.now()) / 1000);
  const abs = Math.abs(seconds);
  if (abs < 45) return 'agora';
  if (abs < 3600) return rtf.format(Math.round(seconds / 60), 'minute');
  if (abs < 86400) return rtf.format(Math.round(seconds / 3600), 'hour');
  if (abs < 7 * 86400) return rtf.format(Math.round(seconds / 86400), 'day');
  return new Date(iso).toLocaleDateString('pt-BR');
}
/* ---- util --------------------------------------------------------------- */
function escapeHTML(value) {
  const node = document.createElement('span');
  node.textContent = value == null ? '' : String(value);
  // innerHTML não escapa aspas, e o resultado também vai dentro de atributos
  return node.innerHTML.replace(/"/g, '&quot;').replace(/'/g, '&#39;');
}

/** Link para o perfil: nome em negrito que leva à página da pessoa (sem handle, só o nome). */
function profileHref(user) { return `profile.html?handle=${encodeURIComponent(String(user?.handle || '').replace(/^@/, ''))}`; }
function userLink(user, inner = `<strong>${escapeHTML(user?.name || 'Usuário')}</strong>`) {
  return user?.handle ? `<a class="user-link" href="${profileHref(user)}">${inner}</a>` : inner;
}
/** Nome do artista com link para a página dele quando o id vem junto. */
function artistLink(name, id) {
  return id ? `<a class="artist-link" href="artist.html?id=${encodeURIComponent(id)}">${escapeHTML(name || '')}</a>` : escapeHTML(name || '');
}

/** plural(2, 'lista') -> "2 listas"; plural(1, 'lista') -> "1 lista"; plural(2, 'álbum', 'álbuns') -> "2 álbuns" */
function plural(n, singular, pluralForm) {
  const value = Number(n) || 0;
  return `${value.toLocaleString('pt-BR')} ${value === 1 ? singular : (pluralForm || singular + 's')}`;
}

/** Avatar redondo: foto se houver, senão a inicial do nome sobre uma cor da paleta derivada do nome. */
const AVATAR_COLORS = [['#f2a93b', '#1a1204'], ['#e5604d', '#1a0a07'], ['#4fa392', '#07120f'], ['#232937', '#f2ede1']];
function avatarHTML(user, size = 40) {
  const name = String(user?.name || user?.handle || '?').trim().replace(/^@/, '');
  let hash = 0;
  for (const ch of name) hash = (hash * 31 + ch.charCodeAt(0)) >>> 0;
  const [bg, fg] = AVATAR_COLORS[hash % AVATAR_COLORS.length];
  const src = user?.avatar && !/avatar-placeholder/.test(user.avatar) ? String(user.avatar).replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;') : '';
  return `<span class="avatar" style="width:${size}px;height:${size}px;font-size:${Math.round(size * 0.42)}px;background:${bg};color:${fg}" aria-hidden="true">${escapeHTML(name.charAt(0).toUpperCase() || '?')}${src ? `<img src="${src}" alt="" loading="lazy" onerror="this.remove()">` : ''}</span>`;
}

function qs(name) {
  return new URLSearchParams(window.location.search).get(name);
}

/** Mensagem legível a partir de um ApiError (primeiro erro de campo, se houver). */
function errorMessage(error, fallback = 'Algo deu errado. Tente novamente.') {
  if (!error) return fallback;
  if (error.errors) {
    const first = Object.values(error.errors).flat().find(Boolean);
    if (first) return String(first);
  }
  return error.message || fallback;
}

/** Desabilita um botão durante uma ação assíncrona e restaura o texto depois. */
function setBusy(button, busy, busyLabel) {
  if (!button) return;
  if (busy) {
    button.dataset.idleLabel = button.textContent;
    button.disabled = true;
    button.setAttribute('aria-busy', 'true');
    if (busyLabel) button.textContent = busyLabel;
  } else {
    button.disabled = false;
    button.removeAttribute('aria-busy');
    if (button.dataset.idleLabel) { button.textContent = button.dataset.idleLabel; delete button.dataset.idleLabel; }
  }
}

/* ---- toast (aria-live) ---------------------------------------------------
   showToast('Adicionado aos favoritos')  |  showToast('Falhou', 'error') */
let toastTimer = null;
function showToast(message, type = 'info') {
  let el = document.querySelector('.toast');
  if (!el) {
    el = document.createElement('div');
    el.className = 'toast';
    document.body.appendChild(el);
  }
  const isError = type === 'error';
  el.setAttribute('role', isError ? 'alert' : 'status');
  el.setAttribute('aria-live', isError ? 'assertive' : 'polite');
  el.classList.toggle('toast--error', isError);
  el.textContent = '';
  // Recoloca o texto no próximo quadro para que leitores de tela anunciem repetições.
  requestAnimationFrame(() => { el.textContent = message; });
  el.classList.add('is-visible');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => el.classList.remove('is-visible'), isError ? 5000 : 2800);
}

/* ---- estrelas ------------------------------------------------------------ */
function starSVG(fillPct) {
  const id = 'sg' + Math.random().toString(36).slice(2, 9);
  return `<svg viewBox="0 0 20 20" aria-hidden="true" focusable="false">
    <defs><clipPath id="${id}"><rect x="0" y="0" width="${fillPct / 5}" height="20"/></clipPath></defs>
    <path d="M10 1.5l2.6 5.4 5.9.7-4.3 4.1 1.1 5.9L10 14.8l-5.3 2.8 1.1-5.9L1.5 7.6l5.9-.7z"
      fill="none" stroke="currentColor" stroke-width="1" opacity=".35"/>
    <path d="M10 1.5l2.6 5.4 5.9.7-4.3 4.1 1.1 5.9L10 14.8l-5.3 2.8 1.1-5.9L1.5 7.6l5.9-.7z"
      fill="currentColor" clip-path="url(#${id})"/>
  </svg>`;
}

/** renderStars(4.5) -> HTML de 5 estrelas parcialmente preenchidas */
function renderStars(rating) {
  const value = Number(rating) || 0;
  const stars = [];
  for (let i = 0; i < 5; i++) stars.push(starSVG(Math.max(0, Math.min(100, (value - i) * 100))));
  return `<span class="stars" role="img" aria-label="${value.toFixed(1).replace('.', ',')} de 5 estrelas">${stars.join('')}</span>`;
}

/* ---- entrada de nota -------------------------------------------------------
   buildRatingInput(container, inicial, onChange) -> { setValue(v) }
   Mouse: metade esquerda da estrela = meia nota. Teclado: Enter/Espaço grava a
   estrela inteira; setas mudam em passos de meia estrela (gravam após 600 ms). */
function buildRatingInput(container, initial = 0, onChange = () => {}, label = 'Sua nota') {
  container.classList.add('rating-input');
  container.setAttribute('role', 'group');
  container.setAttribute('aria-label', label);
  container.innerHTML = '';
  let current = Number(initial) || 0;
  let commitTimer = null;
  const buttons = [];
  const status = document.createElement('span');
  status.className = 'sr-only';
  status.setAttribute('role', 'status');

  const describe = () => (current ? `Nota ${String(current).replace('.', ',')} de 5` : 'Sem nota');
  /* Pinta as estrelas até `shown` (da esquerda para a direita); o hover usa isso como prévia. */
  function paintStars(shown) {
    buttons.forEach((b, idx) => {
      const value = idx + 1;
      b.classList.toggle('is-on', shown >= value);
      b.classList.toggle('is-half', shown >= value - 0.5 && shown < value);
    });
  }
  function paint() {
    paintStars(current);
    buttons.forEach((b, idx) => b.setAttribute('aria-pressed', String(current >= idx + 1)));
    container.dataset.value = String(current);
  }
  // Valor sob o ponteiro: metade esquerda da estrela = meia nota.
  const hoverValue = (event, b, i) => {
    const bounds = b.getBoundingClientRect();
    return event.clientX < bounds.left + bounds.width / 2 ? i - 0.5 : i;
  };
  function commit(value, { immediate = true } = {}) {
    current = value;
    paint();
    status.textContent = describe();
    clearTimeout(commitTimer);
    if (immediate) onChange(current);
    else commitTimer = setTimeout(() => onChange(current), 600);
  }

  for (let i = 1; i <= 5; i++) {
    const b = document.createElement('button');
    b.type = 'button';
    b.setAttribute('aria-label', `${i} estrela${i > 1 ? 's' : ''}`);
    b.innerHTML = '<svg viewBox="0 0 20 20" aria-hidden="true" focusable="false"><path d="M10 1.5l2.6 5.4 5.9.7-4.3 4.1 1.1 5.9L10 14.8l-5.3 2.8 1.1-5.9L1.5 7.6l5.9-.7z" fill="currentColor"/><path class="star-fill" d="M10 1.5l2.6 5.4 5.9.7-4.3 4.1 1.1 5.9L10 14.8l-5.3 2.8 1.1-5.9L1.5 7.6l5.9-.7z"/></svg>';
    b.addEventListener('click', event => {
      // event.detail === 0: ativação por teclado (sem posição do ponteiro) -> estrela inteira.
      const pointer = event.detail > 0 && event.clientX > 0;
      const bounds = b.getBoundingClientRect();
      const half = pointer && event.clientX < bounds.left + bounds.width / 2;
      commit(Math.max(0.5, i - (half ? 0.5 : 0)));
    });
    b.addEventListener('keydown', event => {
      const step = { ArrowRight: 0.5, ArrowUp: 0.5, ArrowLeft: -0.5, ArrowDown: -0.5 }[event.key];
      if (!step) return;
      event.preventDefault();
      commit(Math.min(5, Math.max(0.5, (current || 0) + step)), { immediate: false });
    });
    b.addEventListener('mousemove', event => paintStars(hoverValue(event, b, i)));
    container.appendChild(b);
    buttons.push(b);
  }
  container.addEventListener('mouseleave', paint);
  container.appendChild(status);
  paint();
  return {
    setValue(value) { current = Number(value) || 0; clearTimeout(commitTimer); paint(); status.textContent = describe(); },
  };
}

/* Capa que não carrega: a do Cover Art Archive tenta antes a da Deezer (/api/covers/:mbid
   redireciona para ela ou para o placeholder); qualquer outra vira o placeholder local. */
document.addEventListener('error', (event) => {
  const img = event.target;
  if (!(img instanceof HTMLImageElement) || img.dataset.fallback === 'done') return;
  const caa = !img.dataset.fallback && /coverartarchive\.org\/release-group\/([0-9a-f-]{36})\//i.exec(img.currentSrc || img.src);
  img.dataset.fallback = caa ? 'deezer' : 'done';
  img.src = caa ? `/api/covers/${caa[1]}` : /avatar/i.test(img.currentSrc || img.src) ? 'images/avatar-placeholder.svg' : 'images/cover-placeholder.svg';
}, true);

/* ---- ícones (iconmcp, contorno 1.5) ---------------------------------------
   icon('heart', { filled: true }) preenche o desenho (curtido, favoritado). */
const ICON_PATHS = {
  download: '<line x1="8" y1="2.25" x2="8" y2="9.25"/><path d="M4.75 6 L8 9.25 L11.25 6"/><path d="M2.5 10.5 L2.5 12 C2.5 12.828 3.172 13.5 4 13.5 L12 13.5 C12.828 13.5 13.5 12.828 13.5 12 L13.5 10.5"/>',
  share: '<line x1="5.77" y1="7.14" x2="10.23" y2="4.61"/><line x1="5.77" y1="8.86" x2="10.23" y2="11.39"/><circle cx="11.75" cy="3.75" r="1.75"/><circle cx="4.25" cy="8" r="1.75"/><circle cx="11.75" cy="12.25" r="1.75"/>',
  link: '<g transform="rotate(-45 8 8)"><path d="M7 5.75 H4.75 A2.25 2.25 0 0 0 4.75 10.25 H7"/><path d="M9 5.75 H11.25 A2.25 2.25 0 0 1 11.25 10.25 H9"/><line x1="5.75" y1="8" x2="10.25" y2="8"/></g>',
  lock: '<path d="M5.25 7 V5 A2.75 2.75 0 0 1 10.75 5 V7"/><rect x="3" y="7" width="10" height="7" rx="2"/><line x1="8" y1="9.75" x2="8" y2="11.25"/>',
  bell: '<path d="M3.75 10.75 V6.5 A4.25 4.25 0 0 1 12.25 6.5 V10.75 L13.25 11.75 H2.75 Z"/><line x1="6.5" y1="13.75" x2="9.5" y2="13.75"/>',
  heart: '<path d="M8 13.25 C5.5 11.75 2 9.25 2 5.75 C2 3.9 3.4 2.5 5.15 2.5 C6.45 2.5 7.45 3.25 8 4.35 C8.55 3.25 9.55 2.5 10.85 2.5 C12.6 2.5 14 3.9 14 5.75 C14 9.25 10.5 11.75 8 13.25 Z"/>',
  music: '<path d="M8.25 11.5 L8.25 3.167 C8.25 2.735 8.694 2.444 9.09 2.618 L12.25 4"/><circle cx="6.25" cy="11.5" r="2"/>',
  up: '<g transform="rotate(-90 8 8)"><line x1="2.75" y1="8" x2="13.25" y2="8"/><path d="M8.5 3.25 L13.25 8 L8.5 12.75"/></g>',
  down: '<g transform="rotate(90 8 8)"><line x1="2.75" y1="8" x2="13.25" y2="8"/><path d="M8.5 3.25 L13.25 8 L8.5 12.75"/></g>',
};
function icon(name, { filled = false } = {}) {
  return `<svg class="icon${filled ? ' icon--filled' : ''}" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" focusable="false">${ICON_PATHS[name]}</svg>`;
}

/* Capa da lista: a que a pessoa escolheu; senão o mosaico das capas dos álbuns; lista vazia
   ganha uma das fotos do projeto, sorteada pelo id para não trocar a cada visita. */
const LIST_PHOTOS = ['cha-chuva', 'palco', 'luzes', 'estrada', 'cordas'];
function listCoverHTML(list) {
  if (list.cover) return `<img class="list-cover" src="${escapeHTML(list.cover)}" alt="" loading="lazy">`;
  const covers = (list.covers || []).slice(0, 4);
  if (covers.length >= 4) {
    return `<span class="list-mosaic" aria-hidden="true">${covers.map(c => `<img src="${escapeHTML(encodeURI(thumbCover(c)))}" alt="" loading="lazy">`).join('')}</span>`;
  }
  if (covers.length) return `<img class="list-cover" src="${escapeHTML(encodeURI(covers[0]))}" alt="" loading="lazy">`;
  const hash = [...String(list.id || '')].reduce((sum, ch) => (sum * 31 + ch.charCodeAt(0)) >>> 0, 0);
  return `<img class="list-cover" src="images/lists/${LIST_PHOTOS[hash % LIST_PHOTOS.length]}.jpg" alt="" loading="lazy">`;
}

/** Cartão de lista (página Listas e perfil). */
function listCardHTML(l) {
  return `<a class="card list-card" href="list-detail.html?id=${encodeURIComponent(l.id)}"><div class="list-card__covers">${listCoverHTML(l)}</div>
  <div class="list-card__title">${escapeHTML(l.title)}</div>
  <div class="list-card__meta"><span>${plural(l.itemsCount, 'álbum', 'álbuns')}</span><span>${icon('heart')} ${Number(l.likesCount || 0)}<span class="sr-only"> curtidas</span></span></div></a>`;
}

/** Cria uma lista pelo diálogo padrão e abre a página dela (usado em Listas e no perfil). */
async function openNewListDialog() {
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
}

/* ---- conteúdo só para quem entrou ---------------------------------------- */
/* Prévia desfocada da tela, com Entrar e Criar conta por cima. `next` é a página para voltar depois do login. */
function loginGateHTML(next, message) {
  const back = encodeURIComponent(next);
  const blocks = '<span></span>'.repeat(6);
  return `<div class="login-gate">
    <div class="login-gate__preview" aria-hidden="true">${blocks}</div>
    <div class="login-gate__card">
      <p>${escapeHTML(message)}</p>
      <div class="login-gate__actions"><a class="btn btn--ghost" href="login.html?next=${back}">${icon('lock')} Entrar</a><a class="btn btn--primary" href="register.html?next=${back}">Criar conta</a></div>
    </div>
  </div>`;
}

/* Desfoca o conteúdo real da página (menos o que casar com `keep`) e põe o convite por cima. */
function lockPage(container, next, message, keep = '') {
  [...container.children].forEach(el => { if (!keep || !el.matches(keep)) el.inert = true; });
  container.classList.add('gated');
  const card = document.createElement('div');
  card.innerHTML = loginGateHTML(next, message);
  container.appendChild(card.querySelector('.login-gate__card'));
}

/* ---- cartão de álbum ------------------------------------------------------ */
/* capas pequenas: o Cover Art Archive tem miniatura de 250 px, bem mais leve que a de 500 */
const thumbCover = url => String(url || '').replace('/front-500', '/front-250');

function albumTileHTML(album) {
  const safeId = encodeURIComponent(String(album.id)).replace(/'/g, '%27');
  const fallback = 'images/cover-placeholder.svg';
  return `
  <a class="album-tile" href="${album.href ? escapeHTML(album.href) : `album.html?id=${safeId}`}"><div class="cover"><img src="${escapeHTML(encodeURI(thumbCover(album.cover) || fallback))}" alt="Capa do álbum ${escapeHTML(album.title)}" width="500" height="500" loading="lazy" decoding="async"></div><div class="album-tile__title">${escapeHTML(album.title)}</div><div class="album-tile__artist">${escapeHTML(album.artist)}</div>
    ${album.recommendationReason ? `<div class="album-tile__reason">${escapeHTML(album.recommendationReason)}</div>` : ''}
  </a>`;
}

/* ==========================================================================
   Erros e validação por campo
   Convenção: cada controle tem um <span class="field__error" id="<id>-error">.
   Se não existir, é criado. O erro é ligado ao campo por aria-describedby e
   aria-invalid; o primeiro campo inválido recebe o foco (o leitor de tela lê
   a mensagem). Erros gerais vão em <p data-form-error role="alert">.
   ========================================================================== */
function fieldErrorElement(input) {
  const id = `${input.id}-error`;
  let el = document.getElementById(id);
  if (!el) {
    el = document.createElement('span');
    el.id = id;
    el.className = 'field__error';
    (input.closest('.field') || input.parentNode).appendChild(el);
  }
  return el;
}

function setFieldError(input, message) {
  if (!input) return;
  if (!input.id) input.id = 'f-' + Math.random().toString(36).slice(2, 8);
  const el = fieldErrorElement(input);
  const ids = new Set((input.getAttribute('aria-describedby') || '').split(/\s+/).filter(Boolean));
  el.textContent = message || '';
  if (message) {
    input.setAttribute('aria-invalid', 'true');
    ids.add(el.id);
  } else {
    input.removeAttribute('aria-invalid');
    ids.delete(el.id);
  }
  if (ids.size) input.setAttribute('aria-describedby', [...ids].join(' '));
  else input.removeAttribute('aria-describedby');
}

function setFormError(form, message) {
  let el = form.querySelector('[data-form-error]');
  if (!el) {
    el = document.createElement('p');
    el.className = 'form-error';
    el.setAttribute('data-form-error', '');
    el.setAttribute('role', 'alert');
    form.insertBefore(el, form.firstChild);
  }
  el.textContent = message || '';
  el.hidden = !message;
}

function clearFormErrors(form) {
  form.querySelectorAll('[aria-invalid="true"]').forEach(input => setFieldError(input, ''));
  form.querySelectorAll('.field__error').forEach(el => { el.textContent = ''; });
  const general = form.querySelector('[data-form-error]');
  if (general) { general.textContent = ''; general.hidden = true; }
}

/** Mostra os erros 422 da API ({campo: [msg]}) no campo certo; o resto vai ao erro geral.
 *  aliases: { campo_na_api: 'name_do_input' }. Retorna o primeiro input inválido. */
function applyApiErrors(form, error, aliases = {}) {
  let first = null;
  const unmatched = [];
  const entries = error && error.errors ? Object.entries(error.errors) : [];
  entries.forEach(([key, messages]) => {
    const name = aliases[key] || key.replace(/_([a-z])/g, (_, c) => c.toUpperCase());
    const input = form.querySelector(`[name="${CSS.escape(name)}"]`) || form.querySelector(`[name="${CSS.escape(key)}"]`);
    const text = [].concat(messages).join(' ');
    if (input) { setFieldError(input, text); first = first || input; }
    else unmatched.push(text);
  });
  if (!entries.length || unmatched.length) setFormError(form, unmatched.join(' ') || errorMessage(error));
  if (first) first.focus();
  return first;
}

/** Valida um conjunto de campos: [{input, required, min, max, test, message}]. */
function validateInputs(rules) {
  let first = null;
  rules.forEach(rule => {
    const value = (rule.input.value || '').trim();
    let message = '';
    if (rule.required && !value) message = rule.requiredMessage || 'Preencha este campo.';
    else if (value && rule.min && value.length < rule.min) message = `Use pelo menos ${rule.min} caracteres.`;
    else if (value && rule.max && value.length > rule.max) message = `Use no máximo ${rule.max} caracteres.`;
    else if (value && rule.test && !rule.test(value)) message = rule.message || 'Valor inválido.';
    setFieldError(rule.input, message);
    if (message && !first) first = rule.input;
  });
  if (first) first.focus();
  return !first;
}

/* ==========================================================================
   Diálogos acessíveis (substituem prompt/confirm/alert)
   openDialog({title, description, fields, submitLabel, danger, onSubmit})
     -> Promise: resultado de onSubmit (ou valores) ao concluir; null se cancelado.
   fields: [{name, label, type:'text'|'textarea'|'select', value, required,
             min, max, hint, placeholder, options:[[valor,rótulo]], autocomplete}]
   - role="dialog" + aria-modal, foco preso, Esc fecha, foco volta ao botão de origem.
   - erros 422 da API aparecem no campo; os demais, em <p role="alert">.
   ========================================================================== */
let dialogSeq = 0;
function openDialog({ title, description = '', fields = [], submitLabel = 'Salvar', cancelLabel = 'Cancelar', danger = false, aliases = {}, onSubmit } = {}) {
  return new Promise(resolve => {
    const opener = document.activeElement;
    const uid = `dlg${++dialogSeq}`;
    const overlay = document.createElement('div');
    overlay.className = 'dialog-overlay';

    const fieldHTML = fields.map(f => {
      const id = `${uid}-${f.name}`;
      const hint = f.hint ? `<span class="field__hint" id="${id}-hint">${escapeHTML(f.hint)}</span>` : '';
      const described = f.hint ? ` aria-describedby="${id}-hint"` : '';
      const common = `id="${id}" name="${escapeHTML(f.name)}"${f.required ? ' aria-required="true"' : ''}${described}`;
      if (f.type === 'checkbox') return `<div class="field field--check"><label for="${id}"><input type="checkbox" id="${id}" name="${escapeHTML(f.name)}"${f.value ? ' checked' : ''}${described}> <span>${escapeHTML(f.label)}</span></label>${hint}<span class="field__error" id="${id}-error"></span>
      </div>`;
      let control;
      if (f.type === 'textarea') control = `<textarea ${common} rows="${f.rows || 4}"${f.max ? ` maxlength="${f.max}"` : ''}${f.placeholder ? ` placeholder="${escapeHTML(f.placeholder)}"` : ''}>${escapeHTML(f.value || '')}</textarea>`;
      else if (f.type === 'select') control = `<select ${common}>${(f.options || []).map(([v, l]) => `<option value="${escapeHTML(v)}"${String(v) === String(f.value) ? ' selected' : ''}>${escapeHTML(l)}</option>`).join('')}</select>`;
      else control = `<input type="text" ${common} value="${escapeHTML(f.value || '')}"${f.max ? ` maxlength="${f.max}"` : ''}${f.placeholder ? ` placeholder="${escapeHTML(f.placeholder)}"` : ''}${f.autocomplete ? ` autocomplete="${f.autocomplete}"` : ' autocomplete="off"'}>`;
      return `<div class="field"><label for="${id}">${escapeHTML(f.label)}${f.required ? ' <span aria-hidden="true">*</span>' : ''}</label>${control}${hint}<span class="field__error" id="${id}-error"></span></div>`;
    }).join('');

    overlay.innerHTML = `<div class="dialog" role="dialog" aria-modal="true" aria-labelledby="${uid}-title"${description ? ` aria-describedby="${uid}-desc"` : ''} tabindex="-1"><form novalidate>
        <h2 id="${uid}-title">${escapeHTML(title)}</h2>
        ${description ? `<p class="dialog__desc" id="${uid}-desc">${escapeHTML(description)}</p>` : ''}
        <p class="form-error" data-form-error role="alert" hidden></p>
        ${fieldHTML}
        <div class="dialog__actions">
          <button type="button" class="btn btn--ghost" data-dialog-cancel>${escapeHTML(cancelLabel)}</button>
          <button type="submit" class="btn ${danger ? 'btn--danger' : 'btn--primary'}">${escapeHTML(submitLabel)}</button>
        </div>
      </form></div>`;

    const box = overlay.querySelector('.dialog');
    const form = overlay.querySelector('form');
    const submitButton = form.querySelector('[type="submit"]');

    // Torna o resto da página inerte enquanto o diálogo está aberto.
    const inerted = [...document.body.children].filter(el => !el.inert && el.tagName !== 'SCRIPT' && !el.classList.contains('toast'));
    inerted.forEach(el => { el.inert = true; });
    document.body.appendChild(overlay);
    document.body.classList.add('has-dialog');

    let closed = false;
    function close(result) {
      if (closed) return;
      closed = true;
      document.removeEventListener('keydown', onKeydown, true);
      overlay.remove();
      inerted.forEach(el => { el.inert = false; });
      document.body.classList.remove('has-dialog');
      if (opener && document.contains(opener) && typeof opener.focus === 'function') opener.focus();
      resolve(result);
    }
    function onKeydown(event) {
      if (event.key === 'Escape') { event.preventDefault(); event.stopPropagation(); if (!submitButton.disabled) close(null); return; }
      if (event.key !== 'Tab') return;
      const focusable = [...box.querySelectorAll('button, input, textarea, select, a[href], [tabindex]:not([tabindex="-1"])')].filter(el => !el.disabled && !el.hidden);
      if (!focusable.length) return;
      const firstEl = focusable[0];
      const lastEl = focusable[focusable.length - 1];
      if (event.shiftKey && (document.activeElement === firstEl || document.activeElement === box)) { event.preventDefault(); lastEl.focus(); }
      else if (!event.shiftKey && document.activeElement === lastEl) { event.preventDefault(); firstEl.focus(); }
    }
    document.addEventListener('keydown', onKeydown, true);
    overlay.addEventListener('mousedown', event => { if (event.target === overlay && !submitButton.disabled) close(null); });
    form.querySelector('[data-dialog-cancel]').addEventListener('click', () => close(null));

    form.addEventListener('submit', async event => {
      event.preventDefault();
      clearFormErrors(form);
      const values = {};
      const rules = fields.map(f => {
        const input = form.querySelector(`[name="${CSS.escape(f.name)}"]`);
        values[f.name] = f.type === 'checkbox' ? input.checked : f.type === 'select' ? input.value : input.value.trim();
        return f.type === 'select' || f.type === 'checkbox' ? null : { input, required: f.required, min: f.min, max: f.max, test: f.test, message: f.message, requiredMessage: f.requiredMessage };
      }).filter(Boolean);
      if (!validateInputs(rules)) return;
      if (!onSubmit) { close(values); return; }
      setBusy(submitButton, true, 'Aguarde…');
      try { close(await onSubmit(values)); }
      catch (error) { setBusy(submitButton, false); applyApiErrors(form, error, aliases); }
    });

    const firstField = form.querySelector('input, textarea, select');
    (firstField || submitButton).focus();
    if (firstField && firstField.select) firstField.select();
  });
}

/** confirmDialog({title, message, confirmLabel, danger, onConfirm}) -> Promise<boolean> */
function confirmDialog({ title, message = '', confirmLabel = 'Confirmar', danger = false, onConfirm } = {}) {
  return openDialog({ title, description: message, submitLabel: confirmLabel, danger, onSubmit: async () => { if (onConfirm) await onConfirm(); return true; } }).then(Boolean);
}

/* ==========================================================================
   Abas (padrão WAI-ARIA tabs)
   setupTabs(tablist, { region, onChange, initial })
   - Sem `region`: cada aba aponta (aria-controls) para um painel [data-panel="x"]
     com o mesmo valor de data-tab. Setas mudam e ativam a aba.
   - Com `region`: uma única área de resultados; setas só movem o foco e
     Enter/Espaço ativam (evita requisições a cada seta).
   ========================================================================== */
function setupTabs(tablist, { region = null, onChange = null, initial = null } = {}) {
  const tabs = [...tablist.querySelectorAll('[role="tab"]')];
  if (!tabs.length) return null;
  const base = tablist.id || `tabs${Math.random().toString(36).slice(2, 6)}`;
  const panelFor = tab => (region ? null : document.querySelector(`[data-panel="${CSS.escape(tab.dataset.tab || '')}"]`));
  tabs.forEach((tab, i) => {
    if (!tab.id) tab.id = `${base}-tab-${i}`;
    tab.type = 'button';
    const panel = panelFor(tab);
    if (panel) {
      if (!panel.id) panel.id = `${base}-panel-${i}`;
      panel.setAttribute('role', 'tabpanel');
      panel.setAttribute('aria-labelledby', tab.id);
      tab.setAttribute('aria-controls', panel.id);
    } else if (region) {
      tab.setAttribute('aria-controls', region.id);
    }
  });
  if (region) region.setAttribute('role', 'tabpanel');

  function select(tab, { focus = false, notify = true } = {}) {
    tabs.forEach(t => {
      const on = t === tab;
      t.classList.toggle('is-active', on);
      t.setAttribute('aria-selected', String(on));
      t.tabIndex = on ? 0 : -1;
      const panel = panelFor(t);
      if (panel) { panel.classList.toggle('is-active', on); panel.hidden = !on; }
    });
    if (region) region.setAttribute('aria-labelledby', tab.id);
    if (focus) tab.focus();
    if (notify && onChange) onChange(tab);
  }
  tabs.forEach(tab => {
    tab.addEventListener('click', () => select(tab));
    tab.addEventListener('keydown', event => {
      const move = { ArrowRight: 1, ArrowLeft: -1, Home: 'first', End: 'last' }[event.key];
      if (move === undefined) return;
      event.preventDefault();
      const live = tabs.filter(t => !t.hidden); // abas ocultas (ex.: Spotify sem conexão) ficam fora da navegação
      const at = live.indexOf(tab);
      const next = move === 'first' ? live[0] : move === 'last' ? live[live.length - 1] : live[(at + move + live.length) % live.length];
      if (region) { tabs.forEach(t => { t.tabIndex = t === next ? 0 : -1; }); next.focus(); }
      else select(next, { focus: true });
    });
  });
  const start = (initial && tabs.find(t => t === initial)) || tabs.find(t => t.classList.contains('is-active')) || tabs[0];
  select(start, { notify: false });
  return { select, tabs };
}

/* ==========================================================================
   Comentários de resenha (álbum e faixa)
   renderComments(painel, reviewId, { loggedIn, onCount })
   ========================================================================== */
async function renderComments(panel, reviewId, { loggedIn = false, onCount = () => {} } = {}) {
  panel.classList.add('comments');
  panel.innerHTML = '<p role="status">Carregando comentários…</p>';
  let comments = [];
  try { comments = (await Api.reviewComments(reviewId)).data; }
  catch (error) { panel.innerHTML = `<p role="alert">${escapeHTML(errorMessage(error, 'Não foi possível carregar os comentários.'))}</p>`; return; }

  const uid = `c${reviewId}`;
  const item = c => `<li>${userLink(c.user, avatarHTML(c.user, 24))} ${userLink(c.user)} <time datetime="${escapeHTML(c.date || '')}">${c.date ? new Date(c.date).toLocaleDateString('pt-BR') : ''}</time><p>${escapeHTML(c.body)}</p></li>`;
  panel.innerHTML = `<ul class="comments__list" aria-label="Comentários">${comments.map(item).join('')}</ul>
  <p class="comments__empty" ${comments.length ? 'hidden' : ''}>Sem comentários ainda.</p>${loggedIn ? `<form class="comments__form" novalidate><div class="field"><label for="${uid}-body">Novo comentário</label><textarea id="${uid}-body" name="body" rows="2" maxlength="1000" aria-required="true"></textarea><span class="field__error" id="${uid}-body-error"></span></div><button class="btn btn--primary btn--sm" type="submit">Comentar</button></form>` : '<p class="comments__hint"><a href="login.html">Entre</a> para comentar.</p>'}`;
  const list = panel.querySelector('.comments__list');
  const empty = panel.querySelector('.comments__empty');
  panel.querySelector('form')?.addEventListener('submit', async event => {
    event.preventDefault();
    const form = event.currentTarget;
    const input = form.elements.body;
    clearFormErrors(form);
    if (!validateInputs([{ input, required: true, requiredMessage: 'Escreva um comentário.', max: 1000 }])) return;
    const button = form.querySelector('[type="submit"]');
    setBusy(button, true, 'Enviando…');
    try {
      const { data } = await Api.commentReview(reviewId, input.value.trim());
      list.insertAdjacentHTML('beforeend', item(data));
      empty.hidden = true;
      input.value = '';
      comments.push(data);
      onCount(comments.length);
      showToast('Comentário publicado.');
      input.focus();
    } catch (error) { applyApiErrors(form, error); }
    finally { setBusy(button, false); }
  });
}

/* ---- sino de notificações (só logado; o contêiner [data-bell] vem do nav) ---- */
function setupBell() {
  const wrap = document.querySelector('[data-bell]');
  if (!wrap) return;
  wrap.innerHTML = `<button class="bell__btn" type="button" aria-label="Notificações" aria-haspopup="true" aria-expanded="false">${icon('bell')}<span class="bell__badge" hidden></span></button><div class="bell__panel" hidden>
    <div class="bell__head"><strong>Notificações</strong><button class="btn btn--ghost btn--sm" type="button" data-read-all>Marcar todas como lidas</button></div>
    <ul class="bell__list"></ul>
  </div>`;
  const btn = wrap.querySelector('.bell__btn');
  const badge = wrap.querySelector('.bell__badge');
  const panel = wrap.querySelector('.bell__panel');
  const list = wrap.querySelector('.bell__list');
  const readAll = wrap.querySelector('[data-read-all]');
  const albumHref = n => `album.html?id=${encodeURIComponent(n.review.albumId)}`;
  const item = n => {
    const who = `<strong>${escapeHTML(n.actor.name)}</strong>`;
    const title = n.review ? escapeHTML(n.review.albumTitle) : '';
    const text = n.type === 'follow' ? `${who} começou a seguir você`
      : n.type === 'list_item' ? `${who} adicionou <strong>${escapeHTML(n.album?.title || 'um álbum')}</strong> à lista <strong>${escapeHTML(n.list?.title || '')}</strong>`
      : n.type === 'review_like' ? `${who} curtiu sua resenha de ${title}` : `${who} comentou na sua resenha de ${title}`;
    const href = n.type === 'list_item' && n.list ? `list-detail.html?id=${encodeURIComponent(n.list.id)}`
      : n.type === 'follow' || !n.review ? profileHref(n.actor) : albumHref(n);
    return `<li class="${n.read ? '' : 'is-unread'}"><a href="${href}">${n.read ? '' : '<span class="sr-only">não lida</span>'}${avatarHTML(n.actor, 28)}<span>${text}</span><time datetime="${escapeHTML(n.insertedAt)}">${escapeHTML(relativeTime(n.insertedAt))}</time></a></li>`;
  };
  const paint = ({ data, unreadCount }) => {
    badge.hidden = !unreadCount;
    badge.textContent = unreadCount > 99 ? '99+' : unreadCount;
    btn.setAttribute('aria-label', unreadCount ? `Notificações (${unreadCount} não lidas)` : 'Notificações');
    readAll.hidden = !unreadCount;
    list.innerHTML = data.length ? data.map(item).join('') : '<li class="bell__empty">Nenhuma notificação.</li>';
  };
  let last = { data: [], unreadCount: 0 };
  const load = () => Api.notifications().then(res => { last = res; paint(res); }).catch(() => {});
  const close = ({ focus = false } = {}) => {
    panel.hidden = true; btn.setAttribute('aria-expanded', 'false');
    if (focus) btn.focus();
  };
  btn.addEventListener('click', () => {
    if (!panel.hidden) return close();
    panel.hidden = false; btn.setAttribute('aria-expanded', 'true');
    load();
  });
  readAll.addEventListener('click', async () => {
    try {
      await Api.markNotificationsRead();
      last = { data: last.data.map(n => ({ ...n, read: true })), unreadCount: 0 };
      paint(last);
    } catch (error) { showToast(errorMessage(error), 'error'); }
  });
  document.addEventListener('keydown', e => { if (e.key === 'Escape' && !panel.hidden) close({ focus: true }); });
  document.addEventListener('click', e => { if (!panel.hidden && !wrap.contains(e.target)) close(); });
  // a contagem vem do /api/auth/me; a lista só é buscada ao abrir o sino
  paint({ data: [], unreadCount: Session.meta?.unread || 0 });
}

/** Diálogo de pessoas (seguidores, seguindo, quem curtiu), com botão Seguir.
 *  `loader()` devolve uma promessa de `{ data: [pessoa] }`; `onToggle(pessoa)` roda depois de seguir/deixar de seguir. */
let peopleDialogEl = null;
async function openPeopleDialog(title, loader, { opener = document.activeElement, onToggle } = {}) {
  if (!peopleDialogEl) {
    peopleDialogEl = document.createElement('dialog');
    peopleDialogEl.className = 'people-dialog';
    document.body.appendChild(peopleDialogEl);
  }
  const dialog = peopleDialogEl;
  const me = Session.user;
  let people = [];
  let error = null;
  try { people = (await loader()).data || []; } catch (e) { error = e; }
  dialog.onclose = () => opener?.focus?.();
  const personHTML = (person, i) => `<li>
    ${avatarHTML(person, 36)}
    <a class="people-dialog__who" href="profile.html?handle=${encodeURIComponent(person.handle.replace(/^@/, ''))}">
      <strong>${escapeHTML(person.name)}</strong><span>${escapeHTML(person.handle)}</span>
    </a>
    ${me && person.id !== me.id
      ? `<button class="btn btn--sm ${person.following ? 'btn--ghost' : 'btn--primary'}" type="button" data-i="${i}" aria-pressed="${Boolean(person.following)}">${person.following ? 'Seguindo' : 'Seguir'}</button>`
      : ''}
  </li>`;
  const content = error
    ? `<p role="alert">${escapeHTML(errorMessage(error))}</p>`
    : people.length ? `<ul>${people.map(personHTML).join('')}</ul>` : '<p>Ninguém por aqui ainda.</p>';
  dialog.innerHTML = `<h2>${escapeHTML(title)}</h2>${content}<button class="btn btn--ghost" type="button" data-close>Fechar</button>`;
  dialog.onclick = async event => {
    if (event.target === dialog || event.target.closest('[data-close]')) return dialog.close();
    const btn = event.target.closest('button[data-i]');
    if (!btn) return;
    const person = people[btn.dataset.i];
    btn.disabled = true;
    try {
      if (person.following) await Api.unfollowUser(person.handle); else await Api.followUser(person.handle);
      person.following = !person.following;
      btn.textContent = person.following ? 'Seguindo' : 'Seguir';
      btn.setAttribute('aria-pressed', String(person.following));
      btn.classList.toggle('btn--primary', !person.following);
      btn.classList.toggle('btn--ghost', person.following);
      onToggle?.(person);
    } catch (e) { showToast(errorMessage(e), 'error'); } finally { btn.disabled = false; }
  };
  dialog.showModal();
}

/** Botão "N curtidas" que abre quem curtiu (`kind`: 'review' ou 'list'). Com 0 curtidas não aparece. */
function likersButtonHTML(kind, id, count) {
  return Number(count) > 0 ? `<button class="btn btn--ghost btn--sm" type="button" data-likers="${kind}" data-id="${escapeHTML(id)}">${plural(Number(count), 'curtida')}</button>` : '';
}

/** Atualiza (ou cria/remove) o botão de quem curtiu logo depois do botão de curtir. */
function updateLikersButton(likeBtn, kind, id, count) {
  const next = likeBtn.nextElementSibling;
  const who = next?.matches('[data-likers]') ? next : null;
  if (who) who.remove();
  likeBtn.insertAdjacentHTML('afterend', likersButtonHTML(kind, id, count));
}

document.addEventListener('click', event => {
  const button = event.target.closest('[data-likers]');
  if (!button) return;
  const { likers: kind, id } = button.dataset;
  openPeopleDialog('Curtidas', () => (kind === 'list' ? Api.listLikes(id) : Api.reviewLikes(id)), { opener: button });
});

/* ==========================================================================
   Resenhas de álbum e de faixa: o mesmo cartão e as mesmas ações nas duas páginas
   ========================================================================== */
function reviewHTML(review, { loggedIn, mine }) {
  const id = escapeHTML(review.id);
  const name = escapeHTML(review.user?.name || 'Usuário');
  const ownerActions = mine
    ? `<button class="btn btn--ghost btn--sm" type="button" data-edit-review>Editar<span class="sr-only"> sua resenha</span></button>
       <button class="btn btn--ghost btn--sm" type="button" data-delete-review>Excluir<span class="sr-only"> sua resenha</span></button>`
    : '';
  const footer = loggedIn
    ? `<button class="btn btn--ghost btn--sm" type="button" data-like-review aria-pressed="${Boolean(review.liked)}"
         aria-label="Curtir resenha de ${name}: ${plural(review.likesCount || 0, 'curtida')}">
         <span aria-hidden="true">${icon('heart', { filled: review.liked })}</span>
       </button>
       ${likersButtonHTML('review', review.id, review.likesCount)}
       <button class="btn btn--ghost btn--sm" type="button" data-toggle-comments aria-expanded="false" aria-controls="comments-${id}">
         <span>Comentários (<span data-comment-count>${Number(review.commentsCount || 0)}</span>)</span>
       </button>
       ${ownerActions}`
    : `${likersButtonHTML('review', review.id, review.likesCount) || `<span>${plural(0, 'curtida')}</span>`}
       <span>, ${plural(review.commentsCount || 0, 'comentário')}</span>`;

  return `<article class="review" id="review-${id}" data-review="${id}">
    <div class="review__avatar">${userLink(review.user, avatarHTML(review.user, 44))}</div>
    <div>
      <div class="review__head">
        ${userLink(review.user)}
        ${review.rating ? renderStars(Number(review.rating)) : ''}
        <time datetime="${escapeHTML(review.date)}">${new Date(review.date).toLocaleDateString('pt-BR')}</time>
      </div>
      <p class="review__body">${escapeHTML(review.body)}</p>
      <div class="review__footer">${footer}</div>
      <div id="comments-${id}" data-comments-for="${id}" hidden></div>
    </div>
  </article>`;
}

// Curtir, comentários, editar e excluir. `getReviews` devolve a lista atual; `reload` busca de novo.
function bindReviewActions(listEl, { getReviews, reload, loggedIn, editTitle, deleteTitle, afterDelete }) {
  listEl.addEventListener('click', async event => {
    const article = event.target.closest('[data-review]');
    if (!article) return;
    const reviewId = article.dataset.review;
    const review = getReviews().find(item => String(item.id) === reviewId);
    const likeButton = event.target.closest('[data-like-review]');
    const commentsButton = event.target.closest('[data-toggle-comments]');

    if (likeButton) {
      const liked = likeButton.getAttribute('aria-pressed') === 'true';
      likeButton.disabled = true;
      try {
        const { data } = liked ? await Api.unlikeReview(reviewId) : await Api.likeReview(reviewId);
        review.liked = data.liked;
        review.likesCount = data.likesCount;
        likeButton.setAttribute('aria-pressed', String(data.liked));
        likeButton.setAttribute('aria-label', `Curtir resenha de ${review.user?.name || 'Usuário'}: ${plural(data.likesCount, 'curtida')}`);
        likeButton.firstElementChild.innerHTML = icon('heart', { filled: data.liked });
        updateLikersButton(likeButton, 'review', reviewId, data.likesCount);
      } catch (error) { showToast(errorMessage(error), 'error'); }
      finally { likeButton.disabled = false; }
    } else if (commentsButton) {
      const panel = article.querySelector('[data-comments-for]');
      const open = commentsButton.getAttribute('aria-expanded') !== 'true';
      commentsButton.setAttribute('aria-expanded', String(open));
      panel.hidden = !open;
      const onCount = total => { commentsButton.querySelector('[data-comment-count]').textContent = total; review.commentsCount = total; };
      if (open) await renderComments(panel, reviewId, { loggedIn, onCount });
    } else if (event.target.closest('[data-edit-review]')) {
      const edited = await openDialog({
        title: editTitle,
        submitLabel: 'Salvar resenha',
        fields: [{ name: 'body', label: 'Sua resenha', type: 'textarea', value: review.body, required: true, min: 3, max: 5000, rows: 6, requiredMessage: 'Escreva sua resenha.' }],
        onSubmit: values => Api.updateReview(reviewId, values.body),
      });
      if (!edited) return;
      await reload();
      document.querySelector(`#review-${CSS.escape(reviewId)} [data-edit-review]`)?.focus();
      showToast('Resenha atualizada.');
    } else if (event.target.closest('[data-delete-review]')) {
      const done = await confirmDialog({
        title: deleteTitle,
        message: 'A resenha e seus comentários deixarão de aparecer. Sua nota continua salva.',
        confirmLabel: 'Excluir resenha',
        danger: true,
        onConfirm: () => Api.deleteReview(reviewId)
      });
      if (!done) return;
      await reload();
      afterDelete();
      showToast('Resenha excluída.');
    }
  });
}

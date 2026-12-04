/* ==========================================================================
   Jukeboxd — auth.js  (login.html / register.html)
   Valida no navegador e autentica de verdade contra a API Phoenix.
   Requer js/api.js carregado antes deste arquivo.
   ========================================================================== */
document.addEventListener('DOMContentLoaded', () => {
  const loginForm = document.getElementById('login-form');
  const registerForm = document.getElementById('register-form');

  if (loginForm) {
    loginForm.addEventListener('submit', async (e) => {
      e.preventDefault();
      clearErrors(loginForm);

      const email = document.getElementById('email');
      const password = document.getElementById('password');
      let ok = true;
      ok = validateField(email, v => /\S+@\S+\.\S+/.test(v), 'Informe um e-mail válido.') && ok;
      ok = validateField(password, v => v.length >= 1, 'Informe sua senha.') && ok;
      if (!ok) return;

      await submit(loginForm, () => Api.login(email.value.trim(), password.value), {
        success: 'Entrando…',
        // a API devolve uma mensagem geral (401); mostramos embaixo do campo de senha
        generalErrorField: 'password',
      });
    });

    document.getElementById('guest-btn')?.addEventListener('click', () => {
      window.location.href = 'index.html';
    });
  }

  if (registerForm) {
    registerForm.addEventListener('submit', async (e) => {
      e.preventDefault();
      clearErrors(registerForm);

      const name = document.getElementById('name');
      const handle = document.getElementById('handle');
      const email = document.getElementById('email');
      const password = document.getElementById('password');
      let ok = true;
      ok = validateField(name, v => v.length >= 2, 'Digite seu nome.') && ok;
      ok = validateField(handle, v => /^@?[a-zA-Z0-9_.]{3,20}$/.test(v), 'Use de 3 a 20 letras, números, "." ou "_".') && ok;
      ok = validateField(email, v => /\S+@\S+\.\S+/.test(v), 'Informe um e-mail válido.') && ok;
      ok = validateField(password, v => v.length >= 6, 'A senha precisa ter ao menos 6 caracteres.') && ok;
      if (!ok) return;

      await submit(registerForm, () => Api.register({
        name: name.value.trim(),
        handle: handle.value.trim(),
        email: email.value.trim(),
        password: password.value,
      }), { success: 'Conta criada! Redirecionando…', generalErrorField: 'email' });
    });
  }

  /* envia ao servidor, guarda a sessão e redireciona; mostra os erros da API nos campos */
  async function submit(form, call, { success, generalErrorField }) {
    const button = form.querySelector('button[type="submit"]');
    button.disabled = true;
    try {
      const { token, user } = await call();
      Session.save(token, user);
      showToast(success);
      setTimeout(() => { window.location.href = 'index.html'; }, 500);
    } catch (err) {
      button.disabled = false;
      showApiError(err, generalErrorField);
    }
  }

  function showApiError(err, generalErrorField) {
    if (err.errors) {
      // 422: { campo: ["mensagem"] }
      Object.entries(err.errors).forEach(([field, messages]) => {
        const target = document.getElementById(field + '-error');
        const input = document.getElementById(field);
        if (target) target.textContent = messages[0];
        if (input) input.style.borderColor = 'var(--coral)';
      });
      return;
    }
    const target = document.getElementById(generalErrorField + '-error');
    if (target) target.textContent = err.message;
    showToast(err.message);
  }

  function validateField(input, test, message) {
    const errorEl = document.getElementById(input.id + '-error');
    const valid = test(input.value.trim());
    if (errorEl) errorEl.textContent = valid ? '' : message;
    input.style.borderColor = valid ? '' : 'var(--coral)';
    return valid;
  }

  function clearErrors(form) {
    form.querySelectorAll('.field__error').forEach(el => { el.textContent = ''; });
    form.querySelectorAll('input').forEach(el => { el.style.borderColor = ''; });
  }
});

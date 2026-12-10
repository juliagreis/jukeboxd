/* ==========================================================================
   Jukeboxd: auth.js  (login.html / register.html)
   Valida no navegador (mesmas regras do servidor) e autentica via API Phoenix.
   Erros por campo usam aria-invalid/aria-describedby (ver main.js).
   ========================================================================== */
document.addEventListener('DOMContentLoaded', () => {
  // Quem já entrou não tem o que fazer no login nem no cadastro.
  window.JukeboxdSessionReady?.then(user => { if (user) location.replace(destination()); });

  const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
  const HANDLE = /^@?[a-zA-Z0-9_.]{3,20}$/;

  const loginForm = document.getElementById('login-form');
  if (loginForm) {
    loginForm.addEventListener('submit', async (event) => {
      event.preventDefault();
      clearFormErrors(loginForm);
      const email = loginForm.elements.email;
      const password = loginForm.elements.password;
      const valid = validateInputs([
        { input: email, required: true, requiredMessage: 'Informe seu e-mail.', test: v => EMAIL.test(v), message: 'Informe um e-mail válido.' },
        { input: password, required: true, requiredMessage: 'Informe sua senha.' },
      ]);
      if (!valid) return;
      await submit(loginForm, () => Api.login(email.value.trim(), password.value), 'Entrando…');
    });
    document.getElementById('guest-btn')?.addEventListener('click', () => { window.location.href = 'index.html'; });
  }

  const registerForm = document.getElementById('register-form');
  if (registerForm) {
    registerForm.addEventListener('submit', async (event) => {
      event.preventDefault();
      clearFormErrors(registerForm);
      const { name, handle, email, password } = registerForm.elements;
      const valid = validateInputs([
        { input: name, required: true, requiredMessage: 'Digite seu nome.', min: 2, max: 60 },
        { input: handle, required: true, requiredMessage: 'Escolha um nome de usuário.', test: v => HANDLE.test(v), message: 'Use de 3 a 20 letras, números, "." ou "_".' },
        { input: email, required: true, requiredMessage: 'Informe seu e-mail.', test: v => EMAIL.test(v), message: 'Informe um e-mail válido.' },
        { input: password, required: true, requiredMessage: 'Crie uma senha.', test: v => v.length >= 8 && v.length <= 100, message: 'A senha precisa ter de 8 a 100 caracteres.' },
      ]);
      if (!valid) return;
      await submit(registerForm, () => Api.register({ name: name.value.trim(), handle: handle.value.trim(), email: email.value.trim(), password: password.value }), 'Criando conta…');
    });
  }

  async function submit(form, action, busyLabel) {
    const button = form.querySelector('[type="submit"]');
    setBusy(button, true, busyLabel);
    try {
      await action();
      rememberLogin(true);
      window.location.href = destination();
    } catch (error) {
      setBusy(button, false);
      // 401/429 trazem só uma mensagem geral; 422 traz erros por campo.
      applyApiErrors(form, error);
    }
  }

  function destination() {
    const next = new URLSearchParams(location.search).get('next') || '';
    return /^[a-z0-9-]+\.html$/i.test(next) ? next : 'index.html';
  }
});

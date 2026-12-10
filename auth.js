(() => {
  const { client, getUser, getProfile, getMatches, getNotifications } = window.VybelyBackend;
  const authShell = document.getElementById("auth-shell");
  const views = {
    login: document.getElementById("login-view"),
    register: document.getElementById("register-view"),
    forgot: document.getElementById("forgot-view"),
    recovery: document.getElementById("recovery-view")
  };
  let returnFocusTo = null;
  let noticeTimer;

  function showMessage(id, text, type = "") {
    const message = document.getElementById(id);
    if (!message) return;
    message.textContent = text;
    message.className = `message${type ? ` ${type}` : ""}`;
  }

  function showNotice(text, type = "") {
    const notice = document.getElementById("auth-notice");
    if (!notice) return;
    notice.textContent = text;
    notice.className = `auth-notice is-visible${type ? ` ${type}` : ""}`;
    window.clearTimeout(noticeTimer);
    noticeTimer = window.setTimeout(() => notice.classList.remove("is-visible"), 5500);
  }

  function showView(name) {
    Object.entries(views).forEach(([key, view]) => {
      if (view) view.classList.toggle("active", key === name);
    });
    const title = document.getElementById("auth-title");
    if (title) {
      title.textContent = name === "login"
        ? "Sign in"
        : name === "register"
          ? "Create account"
          : name === "recovery"
            ? "Choose a new password"
            : "Forgot password?";
    }
    const activeInput = views[name]?.querySelector("input");
    if (activeInput) window.setTimeout(() => activeInput.focus(), 100);
  }

  function openAuth(viewName = "login") {
    if (!authShell) return;
    returnFocusTo = document.activeElement;
    authShell.classList.add("is-open");
    authShell.setAttribute("aria-hidden", "false");
    document.body.classList.add("auth-open");
    showView(viewName);
  }

  function closeAuth() {
    if (!authShell) return;
    authShell.classList.remove("is-open");
    authShell.setAttribute("aria-hidden", "true");
    document.body.classList.remove("auth-open");
    if (returnFocusTo instanceof HTMLElement) returnFocusTo.focus();
  }

  function setFormBusy(form, busy) {
    const submit = form.querySelector("[type=submit]");
    if (submit) submit.disabled = busy;
  }

  function reportFormError(id, error) {
    showMessage(id, error.message || "Something went wrong. Please try again.", "error");
  }

  async function refreshHeader(user) {
    const login = document.getElementById("nav-login");
    const profileLink = document.getElementById("nav-profile");
    const signOut = document.getElementById("nav-signout");
    if (!login || !profileLink || !signOut) return;
    login.hidden = Boolean(user);
    profileLink.hidden = !user;
    signOut.hidden = !user;

    if (!user) {
      ["match-count", "messages-count", "notifications-count"].forEach(id => {
        const counter = document.getElementById(id);
        if (counter) counter.textContent = "0";
      });
      return;
    }

    const [matches, notifications] = await Promise.all([getMatches(), getNotifications()]);
    const matchCount = document.getElementById("match-count");
    const messageCount = document.getElementById("messages-count");
    const notificationCount = document.getElementById("notifications-count");
    if (matchCount) matchCount.textContent = String(matches.length);
    if (messageCount) messageCount.textContent = String(matches.length);
    if (notificationCount) {
      notificationCount.textContent = String(notifications.filter(item => !item.read_at).length);
    }
  }

  async function redirectAfterSignIn(user) {
    const profile = await getProfile(user.id);
    window.location.assign(profile?.is_active ? "swipe.html" : "my-profile.html");
  }

  document.querySelectorAll("[data-view]").forEach(button => {
    button.addEventListener("click", () => showView(button.dataset.view));
  });

  document.querySelectorAll(".toggle-password").forEach(button => {
    button.addEventListener("click", () => {
      const password = document.getElementById(button.dataset.target);
      const visible = password.type === "password";
      password.type = visible ? "text" : "password";
      button.setAttribute("aria-label", visible ? "Hide password" : "Show password");
    });
  });

  document.querySelectorAll("[data-auth-open]").forEach(link => {
    link.addEventListener("click", event => {
      event.preventDefault();
      openAuth(link.dataset.authOpen || "login");
    });
  });

  document.querySelector("[data-auth-close]")?.addEventListener("click", closeAuth);
  authShell?.addEventListener("click", event => {
    if (event.target === authShell) closeAuth();
  });
  document.addEventListener("keydown", event => {
    if (event.key === "Escape" && authShell?.classList.contains("is-open")) closeAuth();
  });

  const loginForm = document.getElementById("login-form");
  loginForm?.addEventListener("submit", async event => {
    event.preventDefault();
    showMessage("login-message", "");
    setFormBusy(loginForm, true);
    try {
      const { data, error } = await client.auth.signInWithPassword({
        email: document.getElementById("login-email").value.trim(),
        password: document.getElementById("login-password").value
      });
      if (error) throw error;
      if (!data.user) throw new Error("Sign in did not return a user. Please try again.");
      await redirectAfterSignIn(data.user);
    } catch (error) {
      reportFormError("login-message", error);
    } finally {
      setFormBusy(loginForm, false);
    }
  });

  const registerForm = document.getElementById("register-form");
  registerForm?.addEventListener("submit", async event => {
    event.preventDefault();
    showMessage("register-message", "");
    const firstName = document.getElementById("first-name").value.trim();
    const lastName = document.getElementById("last-name").value.trim();
    const password = document.getElementById("register-password").value;
    if (!firstName || !lastName) {
      showMessage("register-message", "Enter your first and last name.", "error");
      return;
    }
    if (password.length < 8) {
      showMessage("register-message", "Password must be at least 8 characters.", "error");
      return;
    }

    setFormBusy(registerForm, true);
    try {
      const { data, error } = await client.auth.signUp({
        email: document.getElementById("register-email").value.trim(),
        password,
        options: {
          data: { first_name: firstName, last_name: lastName, display_name: `${firstName} ${lastName}` }
        }
      });
      if (error) throw error;
      if (data.session && data.user) {
        window.location.assign("my-profile.html");
        return;
      }
      showMessage("register-message", "Account created. Check your email to confirm it, then sign in to complete your profile.", "success");
    } catch (error) {
      reportFormError("register-message", error);
    } finally {
      setFormBusy(registerForm, false);
    }
  });

  const forgotForm = document.getElementById("forgot-form");
  forgotForm?.addEventListener("submit", async event => {
    event.preventDefault();
    showMessage("forgot-message", "");
    setFormBusy(forgotForm, true);
    try {
      const email = document.getElementById("forgot-email").value.trim();
      const redirectTo = `${window.location.origin}${window.location.pathname}?reset=1`;
      const { error } = await client.auth.resetPasswordForEmail(email, { redirectTo });
      if (error) throw error;
      showMessage("forgot-message", "If an account exists for that email, password reset instructions are on the way.", "success");
    } catch (error) {
      reportFormError("forgot-message", error);
    } finally {
      setFormBusy(forgotForm, false);
    }
  });

  document.querySelectorAll(".social-button").forEach(button => {
    button.addEventListener("click", async () => {
      try {
        const { error } = await client.auth.signInWithOAuth({
          provider: button.dataset.provider.toLowerCase(),
          options: { redirectTo: `${window.location.origin}${window.location.pathname}` }
        });
        if (error) throw error;
      } catch (error) {
        showMessage("login-message", error.message || "Social sign in is unavailable.", "error");
      }
    });
  });

  const recoveryForm = document.getElementById("recovery-form");
  recoveryForm?.addEventListener("submit", async event => {
    event.preventDefault();
    showMessage("recovery-message", "");
    const password = document.getElementById("recovery-password").value;
    const confirmation = document.getElementById("recovery-password-confirm").value;
    if (password.length < 8 || password !== confirmation) {
      showMessage("recovery-message", "Use a password of at least 8 characters and make sure both entries match.", "error");
      return;
    }
    setFormBusy(recoveryForm, true);
    try {
      const { error } = await client.auth.updateUser({ password });
      if (error) throw error;
      showMessage("recovery-message", "Password updated. You can now sign in with it.", "success");
    } catch (error) {
      reportFormError("recovery-message", error);
    } finally {
      setFormBusy(recoveryForm, false);
    }
  });

  document.getElementById("nav-signout")?.addEventListener("click", async () => {
    const { error } = await client.auth.signOut();
    if (error) showNotice(error.message, "error");
    else window.location.assign("hme.html");
  });

  client.auth.onAuthStateChange((event, session) => {
    if (event === "PASSWORD_RECOVERY") {
      openAuth("recovery");
      return;
    }
    window.setTimeout(() => {
      refreshHeader(session?.user || null).catch(error => showNotice(error.message, "error"));
    }, 0);
  });

  getUser()
    .then(user => refreshHeader(user))
    .catch(error => showNotice(error.message, "error"));

  if (window.location.hash === "#auth-shell") openAuth("login");
})();

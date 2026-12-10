(() => {
  const storageKey = "vybely-theme";
  const savedTheme = window.localStorage.getItem(storageKey);
  const initialTheme = savedTheme === "light" ? "light" : "dark";

  function applyTheme(theme) {
    document.documentElement.dataset.theme = theme;
    window.localStorage.setItem(storageKey, theme);

    const color = theme === "dark" ? "#130f18" : "#fbf8f2";
    document.querySelector('meta[name="theme-color"]')?.setAttribute("content", color);

    document.querySelectorAll("[data-theme-toggle]").forEach(button => {
      const nextTheme = theme === "dark" ? "light" : "dark";
      const label = nextTheme === "light" ? "Light mode" : "Dark mode";
      button.setAttribute("aria-label", `Switch to ${label.toLowerCase()}`);
      button.title = `Switch to ${label.toLowerCase()}`;
      const icon = button.querySelector("[data-theme-icon]");
      const text = button.querySelector("[data-theme-label]");
      if (icon) icon.textContent = nextTheme === "light" ? "☼" : "☾";
      if (text) text.textContent = label;
    });
  }

  function bindThemeToggles() {
    document.querySelectorAll("[data-theme-toggle]").forEach(button => {
      button.addEventListener("click", () => {
        const nextTheme = document.documentElement.dataset.theme === "dark" ? "light" : "dark";
        applyTheme(nextTheme);
      });
    });
    applyTheme(document.documentElement.dataset.theme);
  }

  applyTheme(initialTheme);

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", bindThemeToggles, { once: true });
  } else {
    bindThemeToggles();
  }
})();

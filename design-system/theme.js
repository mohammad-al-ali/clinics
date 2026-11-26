// Glass design system: runtime theme and brand colour.
// Markup hooks: [data-toggle-theme], [data-set-hue="188"], [data-hue-slider].
(function () {
  var root = document.documentElement;
  var store = {
    get: function (key) { try { return localStorage.getItem(key); } catch (e) { return null; } },
    set: function (key, value) { try { localStorage.setItem(key, value); } catch (e) { /* private mode */ } },
  };

  function setTheme(theme) {
    root.dataset.theme = theme;
    store.set('g-theme', theme);
    document.querySelectorAll('[data-toggle-theme]').forEach(function (button) {
      button.setAttribute('aria-pressed', String(theme === 'dark'));
    });
  }

  function setHue(hue) {
    root.style.setProperty('--brand-h', hue);
    store.set('g-hue', hue);
    document.querySelectorAll('[data-set-hue]').forEach(function (swatch) {
      swatch.setAttribute('aria-pressed', String(swatch.dataset.setHue === String(hue)));
    });
    document.querySelectorAll('[data-hue-slider]').forEach(function (slider) { slider.value = hue; });
  }

  var prefersDark = window.matchMedia && matchMedia('(prefers-color-scheme: dark)').matches;
  setTheme(store.get('g-theme') || (prefersDark ? 'dark' : 'light'));
  var savedHue = store.get('g-hue');
  if (savedHue) root.style.setProperty('--brand-h', savedHue);

  document.addEventListener('DOMContentLoaded', function () {
    setTheme(root.dataset.theme);
    setHue(savedHue || getComputedStyle(root).getPropertyValue('--brand-h').trim());
  });
  document.addEventListener('click', function (event) {
    var toggle = event.target.closest('[data-toggle-theme]');
    if (toggle) setTheme(root.dataset.theme === 'dark' ? 'light' : 'dark');
    var swatch = event.target.closest('[data-set-hue]');
    if (swatch) setHue(swatch.dataset.setHue);
  });
  document.addEventListener('input', function (event) {
    if (event.target.matches('[data-hue-slider]')) setHue(event.target.value);
  });
})();

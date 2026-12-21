const root = document.documentElement;
const language = document.querySelector('#language');
const share = document.querySelector('#share');
const feedback = document.querySelector('#feedback');

function setLanguage(locale) {
  root.lang = locale;
  language.lang = locale === 'hi' ? 'en' : 'hi';
  language.querySelector('span').textContent = locale === 'hi' ? 'English' : 'हिन्दी';
  feedback.textContent = '';
}
try {
  if (localStorage.getItem('gaon-language') === 'en') setLanguage('en');
} catch { /* Private browsing can disable storage. */ }
language.hidden = false;
language.addEventListener('click', () => {
  setLanguage(language.lang);
  try { localStorage.setItem('gaon-language', root.lang); } catch { /* In-memory toggle still works. */ }
});

share.hidden = false;
share.addEventListener('click', async () => {
  const url = location.origin + '/';
  feedback.textContent = '';
  if (navigator.share) {
    try {
      await navigator.share({title: document.title, url});
      return;
    } catch (error) {
      if (error.name === 'AbortError') return;
    }
  }
  try {
    await navigator.clipboard.writeText(url);
    feedback.textContent = root.lang === 'hi' ? 'लिंक कॉपी हो गया।' : 'Link copied.';
  } catch {
    feedback.textContent = url;
  }
});

// The permanent link works even if metadata is unavailable or scripts are blocked.
fetch('/preview.json', {cache:'no-store'})
  .then(response => response.ok ? response.json() : null)
  .then(data => {
    if (typeof data?.version !== 'string' || !/^\d+\.\d+\.\d+$/.test(data.version)) return;
    const version = document.querySelector('#version');
    version.textContent = 'v' + data.version;
    version.hidden = false;
  })
  .catch(() => {});

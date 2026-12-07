/* Triage site: download buttons, the sign-up, and contact addresses, all fed from config.js. No third-party scripts. */
(function () {
  const set = v => typeof v === 'string' && v.trim() !== '' && !/[<>]/.test(v);
  const pick = (...vs) => vs.find(v => typeof v === 'string' && set(v)) || '';
  // every platform's link, from config.js (typeof: a page with an older config.js still works)
  const LINKS = {
    mac: typeof MAC_DMG_URL === 'string' ? MAC_DMG_URL : '',
    win: pick(typeof WIN_STORE_URL === 'string' ? WIN_STORE_URL : '', typeof WIN_SETUP_URL === 'string' ? WIN_SETUP_URL : ''),
    ios: pick(typeof APP_STORE_URL === 'string' ? APP_STORE_URL : '', typeof TESTFLIGHT_URL === 'string' ? TESTFLIGHT_URL : ''),
    android: typeof ANDROID_APK_URL === 'string' ? ANDROID_APK_URL : '',
  };
  const launched = typeof LAUNCHED === 'boolean' && LAUNCHED;
  // the homepage's buttons link only once LAUNCHED; testers use /get/ before then
  const URLS = launched ? LINKS : {};

  // downloads: a real link once launched and its constant is set; until then a calm "Available December 15" that points at the sign-up
  document.querySelectorAll('[data-dl]').forEach(a => {
    const url = URLS[a.dataset.dl];
    const note = a.querySelector('.dlnote');
    if (set(url)) { a.href = url; a.removeAttribute('aria-disabled'); if (note) note.remove(); return; }
    a.setAttribute('aria-disabled', 'true');
    a.removeAttribute('href'); a.setAttribute('role', 'link'); a.tabIndex = 0;
    if (note) note.textContent = 'Available ' + LAUNCH_DAY;
    const label = a.getAttribute('aria-label') || '';
    if (label && !/available/i.test(label)) a.setAttribute('aria-label', label + ', available ' + LAUNCH_DAY);
    const go = e => { e.preventDefault(); const f = document.querySelector('.signup input[type=email]'); if (f) { f.scrollIntoView({ block: 'center' }); f.focus({ preventScroll: true }); } };
    a.addEventListener('click', go);
    a.addEventListener('keydown', e => { if (e.key === 'Enter' || e.key === ' ') go(e); });
  });
  // the whole download row says so once, too
  const anyLive = Object.values(URLS).some(v => set(v || ''));
  document.querySelectorAll('[data-when-live]').forEach(el => { el.hidden = !anyLive; });
  document.querySelectorAll('[data-until-live]').forEach(el => { el.hidden = anyLive; });

  // the founder's badge: initials until FOUNDER_PHOTO is set (no request for a photo that isn't there)
  const photo = typeof FOUNDER_PHOTO === 'string' ? FOUNDER_PHOTO.trim() : '';
  if (/^img\/[\w.-]+\.(jpe?g|png|webp)$/.test(photo)) document.querySelectorAll('[data-photo]').forEach(el => {
    const root = (document.querySelector('script[src*="site.js"]').getAttribute('src').match(/^((?:\.\.\/)*)/) || ['', ''])[1];
    el.textContent = ''; el.style.background = `center/cover url("${root}${photo}")`;
  });

  // contact addresses
  const MAIL = { privacy: PRIVACY_EMAIL, press: PRESS_EMAIL, support: typeof SUPPORT_EMAIL === 'string' ? SUPPORT_EMAIL : '' };
  document.querySelectorAll('[data-mail]').forEach(el => {
    const m = MAIL[el.dataset.mail];
    if (set(m)) { const a = document.createElement('a'); a.href = 'mailto:' + m; a.textContent = m; el.replaceChildren(a); }
  });

  // Cloudflare Turnstile on the sign-up forms (TURNSTILE_SITE_KEY): loaded once a form scrolls into view
  const TS_KEY = typeof TURNSTILE_SITE_KEY === 'string' ? TURNSTILE_SITE_KEY.trim() : '';
  let tsLoading = null;
  const tsLoad = () => tsLoading || (tsLoading = new Promise((ok, fail) => {
    const sc = document.createElement('script');
    sc.src = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit';
    sc.async = true; sc.onload = () => ok(window.turnstile); sc.onerror = fail;
    document.head.appendChild(sc);
  }));
  function robotCheck(form) {
    const box = form.querySelector('.ts');
    let id = null;
    if (box && TS_KEY) {
      const mount = () => tsLoad().then(t => { if (id === null) id = t.render(box, { sitekey: TS_KEY, theme: 'dark', size: 'flexible' }); }).catch(() => {});
      if ('IntersectionObserver' in window) new IntersectionObserver((es, o) => { if (es.some(e => e.isIntersecting)) { o.disconnect(); mount(); } }).observe(form);
      else mount();
      form.addEventListener('focusin', mount, { once: true });
    }
    return {
      on: !!TS_KEY,
      token: () => (id !== null && window.turnstile ? window.turnstile.getResponse(id) || '' : ''),
      reset: () => { if (id !== null && window.turnstile) window.turnstile.reset(id); },
    };
  }

  // sign-up: POST {email} to the waitlist, answer in place (the beta form, below, has its own)
  document.querySelectorAll('form.signup:not([data-beta])').forEach(form => {
    const input = form.querySelector('input[type=email]'), trap = form.querySelector('input[name=website]'), btn = form.querySelector('button'), msg = form.querySelector('.smsg');
    const say = (t, cls) => { msg.textContent = t; msg.className = 'smsg' + (cls ? ' ' + cls : ''); };
    const robot = robotCheck(form);
    form.addEventListener('submit', async e => {
      e.preventDefault();
      const email = input.value.trim();
      if (!input.checkValidity() || !email) { say('That address doesn’t look right. Check it and try again.', 'err'); input.focus(); return; }
      if (!robot.on) { say('The list is paused for a moment. Try again later.', 'err'); return; }
      if (!robot.token()) { say('One moment: the robot check is still loading. Try again in a second.', 'err'); return; }
      if (!set(WAITLIST_URL)) { say('The list opens in a few days. Nothing was sent.', 'err'); return; }
      btn.disabled = true; say('Sending…');
      try {
        const r = await fetch(WAITLIST_URL, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ email, website: trap ? trap.value : '', turnstile: robot.token() }) });
        const o = await r.json().catch(() => ({}));
        robot.reset();
        if (r.status === 429) { say(o.error || 'That’s a lot of sign-ups from here. Try again in an hour.', 'err'); return; }
        if (o.robot) { say('The robot check didn’t pass. Try again.', 'err'); return; }
        if (!r.ok) throw new Error(String(r.status));
        form.classList.add('done');
        say(o.already ? 'You’re already on the list. One email on ' + LAUNCH_DAY + ', then quiet.'
          : 'Almost there: check your inbox and tap Confirm. Then one email on ' + LAUNCH_DAY + ', and quiet.', 'ok');
      } catch (err) {
        say('Couldn’t reach the list just now. Try again in a minute.', 'err');
      } finally { btn.disabled = false; }
    });
  });

  // beta request: POST {email, computer, phone, website} to the Worker. Alen approves each one; the key comes by email
  // then. "website" is the hidden honeypot.
  document.querySelectorAll('form[data-beta]').forEach(form => {
    const input = form.querySelector('input[type=email]'), trap = form.querySelector('input[name=website]'), btn = form.querySelector('button[type=submit]'), msg = form.querySelector('.smsg');
    const say = (t, cls) => { msg.textContent = t; msg.className = 'smsg' + (cls ? ' ' + cls : ''); };
    const pick = n => { const c = form.querySelector('input[name=' + n + ']:checked'); return c ? c.value : ''; };
    const robot = robotCheck(form);
    const url = typeof BETA_URL === 'string' ? BETA_URL : '';
    form.addEventListener('submit', async e => {
      e.preventDefault();
      const email = input.value.trim(), computer = pick('computer'), phone = pick('phone');
      if (!input.checkValidity() || !email) { say('That address doesn’t look right. Check it and try again.', 'err'); input.focus(); return; }
      if (!computer) { say('Pick which computer you’ll test on.', 'err'); form.querySelector('input[name=computer]').focus(); return; }
      if (!phone) { say('Pick which phone, or “No phone”.', 'err'); form.querySelector('input[name=phone]').focus(); return; }
      if (!robot.on) { say('Beta requests are paused for a moment. Try again later.', 'err'); return; }
      if (!robot.token()) { say('One moment: the robot check is still loading. Try again in a second.', 'err'); return; }
      if (!set(url)) { say('Beta requests open in a few days. Nothing was sent.', 'err'); return; }
      btn.disabled = true; say('Sending…');
      try {
        const r = await fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ email, computer, phone, website: trap ? trap.value : '', turnstile: robot.token() }) });
        const o = await r.json().catch(() => ({}));
        robot.reset();
        if (r.ok && o.already && o.status === 'approved') { form.classList.add('done'); say('That address is already in. Your key went there: check spam, or write to hello@triage.fyi.', 'ok'); }
        else if (r.ok && o.already) { form.classList.add('done'); say('That address is already on the list. We’ll email you when you’re in.', 'ok'); }
        else if (r.ok) { form.classList.add('done'); say('Thanks — you’re on the list. We’ll email you when you’re in.', 'ok'); }
        else if (o.full) say('The beta is full. Thank you for wanting in: join the launch list on the homepage.', 'err');
        else if (o.closed) say('The beta isn’t taking requests right now. Write to hello@triage.fyi and we’ll see what we can do.', 'err');
        else if (o.robot) say('The robot check didn’t pass. Try again.', 'err');
        else if (r.status === 429) say(o.error || 'That’s a lot of requests from here. Try again in an hour.', 'err');
        else say(o.error || 'Couldn’t send it just now. Try again in a minute.', 'err');
      } catch (err) {
        say('Couldn’t reach the beta just now. Try again in a minute.', 'err');
      } finally { btn.disabled = false; }
    });
  });
})();

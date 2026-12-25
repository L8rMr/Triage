/* Triage site: download tiles, the sign-up, contact addresses (all fed from config.js), and our own count-only stats. No third-party scripts. */
(function () {
  const set = v => typeof v === 'string' && v.trim() !== '' && !/[<>]/.test(v);
  const pick = (...vs) => vs.find(v => typeof v === 'string' && set(v)) || '';
  // config.js's top-level consts aren't window properties, so read them by name (typeof: an older config.js still works)
  const CFG = {
    MAC_DMG_URL: typeof MAC_DMG_URL === 'string' ? MAC_DMG_URL : '',
    WIN_STORE_URL: typeof WIN_STORE_URL === 'string' ? WIN_STORE_URL : '',
    WIN_SETUP_URL: typeof WIN_SETUP_URL === 'string' ? WIN_SETUP_URL : '',
    APP_STORE_URL: typeof APP_STORE_URL === 'string' ? APP_STORE_URL : '',
    TESTFLIGHT_URL: typeof TESTFLIGHT_URL === 'string' ? TESTFLIGHT_URL : '',
    TESTFLIGHT_LIVE: typeof TESTFLIGHT_LIVE === 'boolean' && TESTFLIGHT_LIVE,
    ANDROID_APK_URL: typeof ANDROID_APK_URL === 'string' ? ANDROID_APK_URL : '',
  };
  const str = n => CFG[n], flag = n => CFG[n];
  // the site root as this page reaches it ("" on the homepage, "../" one folder down), from this script's own src
  const ROOT = ((document.querySelector('script[src*="site.js"]') || { getAttribute: () => '' }).getAttribute('src').match(/^((?:\.\.\/)*)/) || ['', ''])[1];
  // every platform's link, from config.js. Not gated on LAUNCHED (that flag only decides search indexing).
  const iosStore = str('APP_STORE_URL'), iosTF = flag('TESTFLIGHT_LIVE') ? str('TESTFLIGHT_URL') : '';
  const LINKS = {
    mac: pick(str('MAC_DMG_URL')),
    win: pick(str('WIN_STORE_URL'), str('WIN_SETUP_URL')),
    ios: pick(iosStore, iosTF) || ROOT + 'get/?p=ios',
    android: pick(str('ANDROID_APK_URL')),
  };
  const NAME = { mac: 'Mac', win: 'Windows', ios: 'iPhone', android: 'Android' };
  const ACTION = {
    mac: 'Download', android: 'Download',
    win: set(str('WIN_STORE_URL')) ? 'Microsoft Store' : 'Download',
    ios: set(iosStore) ? 'App Store' : set(iosTF) ? 'TestFlight beta' : 'Download',
  };
  // the visitor's own platform: ?p= wins (the apps' QR codes use it); iPadOS says "Macintosh" but has a touch screen
  const ua = navigator.userAgent || '';
  const touchMac = /Macintosh/.test(ua) && (navigator.maxTouchPoints || 0) > 1;
  const asked = (new URLSearchParams(location.search).get('p') || '').toLowerCase().replace(/^(iphone|ipad)$/, 'ios').replace(/^(pc|windows)$/, 'win');
  const OS = NAME[asked] ? asked : /iPhone|iPad|iPod/.test(ua) || touchMac ? 'ios' : /Android/i.test(ua) ? 'android'
    : /Windows/.test(ua) ? 'win' : /Macintosh|Mac OS X/.test(ua) ? 'mac' : '';
  window.TRIAGE = { os: OS, links: LINKS, name: NAME };

  // download tiles: each one is the download, highlighted for this device. Nothing ever downloads on its own.
  const winExe = LINKS.win && LINKS.win === pick(str('WIN_SETUP_URL'));
  document.querySelectorAll('[data-dl]').forEach(a => {
    const k = a.dataset.dl, url = LINKS[k] || ROOT + 'get/?p=' + k;
    a.href = url;
    const act = a.querySelector('.act');
    if (act) act.textContent = LINKS[k] ? ACTION[k] : 'Coming soon';
    if (NAME[k]) a.setAttribute('aria-label', (k === 'ios' && ACTION.ios === 'Join the beta' ? 'Join the Triage beta for iPhone' : 'Download Triage for ' + NAME[k]) + (k === OS ? ' (this device)' : ''));
    if (k === OS) a.classList.add('here');
    if (k === 'win' && winExe) a.addEventListener('click', () => document.querySelectorAll('[data-winhint]').forEach(h => { h.hidden = false; }));
  });
  // unsigned Windows installer: one quiet line on how to get past SmartScreen, shown to Windows visitors
  if (winExe && OS === 'win') document.querySelectorAll('[data-winhint]').forEach(h => { h.hidden = false; });

  // the founder's badge: initials until FOUNDER_PHOTO is set (no request for a photo that isn't there)
  const photo = typeof FOUNDER_PHOTO === 'string' ? FOUNDER_PHOTO.trim() : '';
  if (/^img\/[\w.-]+\.(jpe?g|png|webp)$/.test(photo)) document.querySelectorAll('[data-photo]').forEach(el => {
    el.textContent = ''; el.style.background = `center/cover url("${ROOT}${photo}")`;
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
      const mount = () => tsLoad().then(t => { if (id === null) id = t.render(box, { sitekey: TS_KEY, theme: 'light', size: 'flexible' }); }).catch(() => {});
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
    // /beta/ asks with two radio rows; the homepage with one row of device chips (name=dev), mapped to the same two fields
    const chips = [...form.querySelectorAll('input[name=dev]')];
    chips.forEach(c => { if (c.value === OS) c.checked = true; });
    const fromChips = n => {
      const on = v => chips.some(c => c.checked && c.value === v);
      if (n === 'computer') return on('mac') && on('win') ? 'both' : on('mac') ? 'mac' : on('win') ? 'windows' : '';
      return on('ios') ? 'iphone' : on('android') ? 'android' : 'none';
    };
    const pick = n => { if (chips.length) return fromChips(n); const c = form.querySelector('input[name=' + n + ']:checked'); return c ? c.value : ''; };
    const robot = robotCheck(form);
    const url = typeof BETA_URL === 'string' ? BETA_URL : '';
    form.addEventListener('submit', async e => {
      e.preventDefault();
      const email = input.value.trim(), computer = pick('computer'), phone = pick('phone');
      if (!input.checkValidity() || !email) { say('That address doesn’t look right. Check it and try again.', 'err'); input.focus(); return; }
      if (!computer) { say(chips.length ? 'Pick Mac or Windows too: the beta key unlocks the computer app.' : 'Pick which computer you’ll test on.', 'err'); form.querySelector('input[name=' + (chips.length ? 'dev' : 'computer') + ']').focus(); return; }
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
        else if (o.full) say('The beta is full. Thank you for wanting in: the 14-day trial is free at triage.fyi/get.', 'err');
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

/* Site stats: page views, where people click, and how far they get toward checkout. Counts only, sent to our own
   Worker (/api/stats): no cookies, no IDs, nothing about you; with a visit's first page, the name of the site that linked here. A step counts once per browser tab; the tab remembers that
   in sessionStorage, which never leaves your browser. Off when Global Privacy Control is on. */
(function () {
  if (window.top !== window || /[?&]nostats/.test(location.search) || navigator.webdriver || navigator.globalPrivacyControl) return;
  const path = location.pathname.replace(/index\.html$/, '').toLowerCase();
  if (!/^\/[a-z0-9\-/]{0,60}$/.test(path)) return;
  const w = () => innerWidth >= 1000 ? 'd' : innerWidth >= 640 ? 't' : 'm';
  let q = [{ t: 'v' }];
  function step(s) {
    try { if (sessionStorage.getItem('st:' + s)) return; sessionStorage.setItem('st:' + s, '1'); } catch (e) {}
    q.push({ t: 's', s: s });
  }
  // where this visit came from: only with the tab's first page view, as a site name (never the full address) or a campaign tag
  let from = null;
  try { if (!sessionStorage.getItem('st:visit')) {
    const qs = new URLSearchParams(location.search), tag = (qs.get('utm_source') || qs.get('ref') || '').toLowerCase().replace(/[^a-z0-9_.-]/g, '').slice(0, 40);
    let host = ''; try { host = document.referrer ? new URL(document.referrer).hostname.toLowerCase() : ''; } catch (e) {}
    from = { r: host && host !== location.hostname ? host : undefined, u: tag || undefined };
  } } catch (e) {}
  function flush() {
    if (!q.length) return;
    const b = { p: path, w: w(), e: q.splice(0, 40) };
    if (from) { b.r = from.r; b.u = from.u; from = null; }
    const body = JSON.stringify(b);
    try { navigator.sendBeacon('/api/stats', new Blob([body], { type: 'text/plain' })); } catch (e) {}
  }
  window.TriageStats = { step: step };
  step('visit');
  if (/^\/buy\//.test(path)) step('pricing');
  if (/^\/beta\//.test(path)) step('beta');
  const pricing = document.getElementById('pricing');
  if (pricing && 'IntersectionObserver' in window) {
    const io = new IntersectionObserver(es => { if (es.some(e => e.isIntersecting)) { step('pricing'); io.disconnect(); } }, { threshold: 0.4 });
    io.observe(pricing);
  }
  document.addEventListener('click', e => {
    const d = document.documentElement, H = Math.max(d.scrollHeight, 1), W = Math.max(d.clientWidth, 1);
    const el = e.target.closest('a, button, [role="tab"], figure, summary');
    let label = '';
    if (el) {
      const fc = el.matches('figure') && el.querySelector('figcaption');
      label = (el.getAttribute('aria-label') || (fc ? fc.firstChild.textContent : el.textContent) || '').replace(/\s+/g, ' ').trim().slice(0, 40);
      const href = el.getAttribute('href') || '';
      // any link straight to an app's file or store page is a download, wherever it is on the site
      const T = window.TRIAGE || {}, L = T.links || {}, dl = el.getAttribute('data-dl') || Object.keys(L).find(k => /^https:/.test(L[k]) && el.href === L[k]);
      if (dl) { step('download'); step('dl-' + dl); }
      else if (/(^|\/)buy\/?(\?|#|$)/.test(href) || (/^\/buy\//.test(path) && el.matches('button'))) step('buy');
      else if (/(^|\/)beta\/?(\?|#|$)/.test(href)) step('beta');
    }
    q.push({ t: 'c', x: e.pageX / W, y: e.pageY / H, l: label });
    if (q.length >= 30) flush();
  }, { capture: true, passive: true });
  addEventListener('pagehide', flush);
  document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'hidden') flush(); });
  setTimeout(flush, 4000);
})();

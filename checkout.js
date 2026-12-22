/* Paddle.js overlay checkout for /buy/ and /renew/, fed from config.js (PADDLE_CLIENT_TOKEN, PADDLE_PRICES).
   Only an allow-list reaches Paddle: the plan picks a price id; a discount code that looks like one; for a renewal, the
   key (and its id) as custom_data, which the Worker checks before re-minting. Nothing else from the address bar. */
var TriageCheckout = (function () {
  var token = typeof PADDLE_CLIENT_TOKEN === 'string' ? PADDLE_CLIENT_TOKEN.trim() : '';
  var prices = typeof PADDLE_PRICES === 'object' && PADDLE_PRICES ? PADDLE_PRICES : {};
  var ready = /^(live|test)_[A-Za-z0-9]+$/.test(token);
  var loading = null;
  function load() {
    if (loading) return loading;
    loading = new Promise(function (ok, fail) {
      var s = document.createElement('script');
      s.src = 'https://cdn.paddle.com/paddle/v2/paddle.js';
      s.onload = function () {
        try {
          if (token.indexOf('test_') === 0) window.Paddle.Environment.set('sandbox');
          window.Paddle.Initialize({ token: token, eventCallback: function (e) { var st = window.TriageStats; if (e && st && e.name === 'checkout.loaded') st.step('checkout'); if (e && st && e.name === 'checkout.completed') st.step('paid'); if (e && e.name === 'checkout.completed' && TriageCheckout.onDone) TriageCheckout.onDone(); } });
          ok(window.Paddle);
        } catch (err) { fail(err); }
      };
      s.onerror = fail;
      document.head.appendChild(s);
    });
    return loading;
  }
  /* plan: pro | family | lifetime | renew. opts: {discount, key, renewOf} */
  function open(plan, opts) {
    opts = opts || {};
    var price = prices[plan];
    if (!ready || !price) return Promise.reject(new Error('no checkout'));
    return load().then(function (P) {
      var o = { items: [{ priceId: price, quantity: 1 }], settings: { displayMode: 'overlay', theme: 'light', allowLogout: false } };
      if (opts.discount && /^[A-Za-z0-9_-]{1,40}$/.test(opts.discount)) o.discountCode = opts.discount;
      if (plan === 'renew') o.customData = { plan: 'renew', key: opts.key, renew_of: opts.renewOf };
      P.Checkout.open(o);
    });
  }
  /* the allow-listed bits of this page's address */
  function params() {
    var q = new URLSearchParams(location.search), plan = (q.get('plan') || 'pro').toLowerCase();
    var d = q.get('discount_code') || q.get('discount') || '';
    // Family and Founder's Lifetime are retired and their prices are archived in Paddle: old links get Pro
    return { plan: plan === 'renew' ? 'renew' : 'pro', discount: /^[A-Za-z0-9_-]{1,40}$/.test(d) ? d : '' };
  }
  return { ready: ready, open: open, params: params, onDone: null };
})();

/* A foldable phone drawn from plain boxes: two leaves on a hinge.
   The cover screen sits on the back of the left leaf. Open it and the left leaf swings across to show
   the big screen over both leaves; turn it a quarter and fold it halfway and it stands up like a laptop.
   The screens are the live canvases from scenes.js: `outer` is the cover, `inner` the big screen. */
(function () {
  const lerp = (a, b, t) => a + (b - a) * t;
  const clamp = (x, a = 0, b = 1) => Math.max(a, Math.min(b, x));
  const ASPECT = 1125 / 800;                // one leaf: half the big screen

  function Fold(host, inner, outer) {
    const el = document.createElement('div');
    el.className = 'fold';
    el.innerHTML =
      '<i class="ffloor"></i><div class="fdev">' +
        '<div class="fl r"><div class="ff in"><div class="fs"></div></div><i class="fedge"></i></div>' +
        '<div class="fl l"><div class="ff in"><div class="fs"></div></div><div class="ff out"><div class="fs"></div><i class="fcam"></i></div></div>' +
      '</div>';
    host.appendChild(el);
    const dev = el.querySelector('.fdev'), L = el.querySelector('.fl.l'), R = el.querySelector('.fl.r'), floor = el.querySelector('.ffloor');
    // the right leaf shows the big screen's right half directly; the left leaf gets a copy of the left half
    const left = document.createElement('canvas'); left.width = inner.width / 2; left.height = inner.height;
    const lx = left.getContext('2d');
    inner.classList.add('fin'); left.classList.add('fleft'); outer.classList.add('fout');
    R.querySelector('.ff.in .fs').appendChild(inner);
    L.querySelector('.ff.in .fs').appendChild(left);
    L.querySelector('.ff.out .fs').appendChild(outer);

    let st = { open: 0, lap: 0 }, P = 200, sc = 1, sl = 1, W = 0, H = 0;
    const size = () => {
      W = host.clientWidth; H = host.clientHeight; if (!W || !H) return;
      P = Math.max(60, Math.min(W * .47, H * .9 / ASPECT));                    // open: two leaves side by side
      sc = clamp(Math.min(W * .78 / P, H * .9 / (ASPECT * P)), 1, 1.45);       // closed: one leaf, shown bigger
      sl = clamp(Math.min(W * .8 / (ASPECT * P), H * .62 / (1.45 * P)), .5, 1.15); // laptop: turned, standing
      el.style.setProperty('--P', P.toFixed(1) + 'px');
      apply();
    };
    const apply = () => {
      const o = clamp(st.open), k = clamp(st.lap);
      const closedness = 1 - o;
      const s = k > 0 ? lerp(1, sl, k) : lerp(sc, 1, o);
      // closed, the cover sits over the right leaf: slide it to the middle
      const shift = -P / 2 * closedness * (1 - k);
      const yaw = -16 * closedness * (1 - k), pitch = lerp(4, 0, o) + 58 * k, roll = -90 * k;
      dev.style.transform = `translate(-50%,-50%) translateX(${shift.toFixed(1)}px) translateY(${(P * .26 * s * k).toFixed(1)}px) scale(${s.toFixed(4)}) rotateX(${pitch.toFixed(2)}deg) rotateY(${yaw.toFixed(2)}deg) rotateZ(${roll.toFixed(2)}deg)`;
      L.style.transform = `rotateY(${(180 * closedness).toFixed(2)}deg)`;
      R.style.transform = `rotateY(${(-46 * k).toFixed(2)}deg)`;
      el.classList.toggle('fshut', o < .5);
      
      floor.style.opacity = (.55 + .3 * k).toFixed(3);
      floor.style.transform = `translate(-50%,-50%) translateY(${(lerp(ASPECT * P * s / 2 + 8, P * s * .78, k)).toFixed(1)}px) scaleX(${lerp(lerp(.6 * sc, 2.1, o), 1.7 * s, k).toFixed(3)})`;
    };
    new ResizeObserver(size).observe(host); size();
    return {
      el,
      set(next) { Object.assign(st, next); apply(); },
      // copy the big screen's left half onto the left leaf (only while any of it can be seen)
      sync() { if (st.open <= .02) return; lx.setTransform(1, 0, 0, 1, 0, 0); lx.drawImage(inner, 0, 0, inner.width / 2, inner.height, 0, 0, left.width, left.height); },
      get state() { return st; }
    };
  }
  window.Fold = Fold;
})();

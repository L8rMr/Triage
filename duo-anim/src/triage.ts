// Triage landing page: the device driven by page scroll, with live app screens laid over its displays.
import { MathUtils, Vector3 } from 'three';
import { createFoldable, loadModel, prefetchModel } from './device/foldable';
import { loadLockScreen } from './device/screens';
import { createStage } from './stage/stage';

export interface DuoState {
  /** 0 = closed, 1 = flat open */
  openness: number;
  /** camera distance; smaller = closer */
  distance: number;
  pitch: number;
  yaw: number;
  /** device turn on its own axes */
  pose?: [number, number, number];
  lift?: number;
  /** force which display is sharp and lit (otherwise: outer when closed, inner when flat open) */
  focus?: 'inner' | 'outer' | null;
}

export interface Corners {
  /** four client-space points: top-left, top-right, bottom-right, bottom-left */
  inner: [number, number][] | null;
  outer: [number, number][] | null;
}

export interface Duo {
  set(state: DuoState): void;
  panels(inner: HTMLCanvasElement | null, outer: HTMLCanvasElement | null): void;
  onFrame(cb: (corners: Corners, state: DuoState) => void): void;
  /** call before each render to repaint live screens; return true if the panel canvases changed */
  onPaint(cb: (t: number) => boolean | 'inner' | 'outer'): void;
  active(on: boolean): void;
  readonly canvas: HTMLCanvasElement;
}

/** Start every download now (model, its textures, the lock screen art) so mounting later is just parsing. */
let lockScreen: ReturnType<typeof loadLockScreen> | null = null;
const getLock = () => (lockScreen ??= loadLockScreen());
export function prefetchDuo(textures: string[] = []): void {
  prefetchModel(); getLock();
  for (const name of textures) fetch(`${import.meta.env.BASE_URL}assets/textures/${name}`, { priority: 'low' } as RequestInit).catch(() => {});
}

export async function mountDuo(host: HTMLElement): Promise<Duo> {
  const obstacle = document.createElement('div');
  obstacle.style.cssText = 'position:absolute;width:0;height:0;pointer-events:none';
  host.appendChild(obstacle);
  const [model, lock] = await Promise.all([loadModel(), getLock()]);
  const stage = createStage(host, obstacle);
  stage.setOrbitEnabled(false);
  // the page scrolls through the device: it never takes touches or the wheel
  const cv = stage.renderer.domElement; cv.style.touchAction = 'pan-y'; cv.style.pointerEvents = 'none';
  const foldable = createFoldable(model, lock, stage.renderer.capabilities.getMaxAnisotropy(), stage.scene.environment);
  stage.content.add(foldable.root);
  await stage.renderer.compileAsync(stage.scene, stage.camera);

  let want: DuoState = { openness: 0, distance: 47, pitch: Math.PI / 2, yaw: -0.12 };
  const now: DuoState = { ...want, pose: [0, 0, 0], lift: 0 };
  let listener: ((c: Corners, s: DuoState) => void) | null = null;
  let painter: ((t: number) => boolean | 'inner' | 'outer') | null = null;
  let running = true;
  let force = 6;
  let fresh = true;
  new ResizeObserver(() => { force = 6; }).observe(host);
  let focus: 'inner' | 'outer' | null = null;
  const eye = new Vector3();
  const v = new Vector3();

  function project(x: number, y: number, z: number): [number, number] {
    v.set(x, y, z);
    foldable.root.localToWorld(v);
    v.project(stage.camera);
    const r = stage.renderer.domElement.getBoundingClientRect();
    return [r.left + ((v.x + 1) / 2) * r.width, r.top + ((1 - v.y) / 2) * r.height];
  }
  function hinge(x: number, z: number, angle: number): [number, number] {
    const c = Math.cos(angle), s = Math.sin(angle);
    const pz = z - 0.275454;
    return [c * x + s * pz, -s * x + c * pz + 0.275454];
  }
  function corners(): Corners {
    const o = now.openness;
    const out: Corners = { inner: null, outer: null };
    if (o > 0.995) {
      const b = foldable.boxes.inner;
      const z = b.max.z + 0.002;
      out.inner = [
        project(b.min.x, b.max.y, z), project(b.max.x, b.max.y, z),
        project(b.max.x, b.min.y, z), project(b.min.x, b.min.y, z),
      ];
    }
    if (o < 0.005) {
      // the outer display rides on the cover half, turned about the hinge
      const b = foldable.boxes.outer;
      const angle = (1 - o) * Math.PI;
      const z = b.min.z - 0.002;
      const pt = (x: number, y: number): [number, number] => {
        const [hx, hz] = hinge(x, z, angle);
        return project(hx, y, hz);
      };
      // seen from the front once closed, the mirrored x flips left and right
      out.outer = [pt(b.max.x, b.max.y), pt(b.min.x, b.max.y), pt(b.min.x, b.min.y), pt(b.max.x, b.min.y)];
    }
    return out;
  }

  let last = performance.now();
  function frame(t: number): void {
    const dt = Math.min((t - last) / 1000, 0.05);
    last = t;
    const k = 1 - Math.exp(-dt * 9);
    now.openness = Math.abs(want.openness - now.openness) < 0.0008 ? want.openness : MathUtils.lerp(now.openness, want.openness, k);
    now.distance = MathUtils.lerp(now.distance, want.distance, k);
    now.pitch = MathUtils.lerp(now.pitch, want.pitch, k);
    now.yaw = MathUtils.lerp(now.yaw, want.yaw, k);
    const p = want.pose ?? [0, 0, 0];
    now.pose = [MathUtils.lerp(now.pose![0], p[0], k), MathUtils.lerp(now.pose![1], p[1], k), MathUtils.lerp(now.pose![2], p[2], k)];
    now.lift = MathUtils.lerp(now.lift ?? 0, want.lift ?? 0, k);
    const painted = painter ? painter(t) : false;
    if (painted) foldable.refreshPanels(painted === true ? undefined : painted);
    // nothing moved and no screen changed: keep the last frame instead of re-rendering the whole device
    const p0 = want.pose ?? [0, 0, 0];
    const moving = Math.abs(want.openness - now.openness) > 1e-4 || Math.abs(want.distance - now.distance) > 1e-3 || Math.abs(want.pitch - now.pitch) > 1e-4 ||
      Math.abs(want.yaw - now.yaw) > 1e-4 || Math.abs(p0[2] - now.pose![2]) > 1e-4 || Math.abs((want.lift ?? 0) - (now.lift ?? 0)) > 1e-4;
    if (!moving && !painted && force <= 0) return;
    if (force > 0) force--;
    foldable.setOpenness(now.openness);
    const f = want.focus !== undefined ? want.focus : now.openness < 0.02 ? 'outer' : now.openness > 0.98 ? 'inner' : null;
    if (f !== focus) { focus = f; foldable.setFocus(f); foldable.setBlend(1); }
    foldable.advanceBlend(dt / 0.5);
    stage.setPose(now.pose);
    stage.setOffset([0, now.lift]);
    stage.applyView({ distance: now.distance, pitch: now.pitch, yaw: now.yaw });
    eye.copy(stage.eyeInContent());
    const reach = eye.length();
    foldable.setViewpoint(eye, reach > 0 ? MathUtils.clamp(eye.z / reach, 0, 1) ** 1.5 : 1);
    foldable.render(stage.renderer);
    stage.render();
    listener?.(corners(), now);
  }
  stage.renderer.setAnimationLoop(frame);
  return {
    set(state) { const f = want.focus; want = { ...want, ...state }; if (want.focus !== f) force = Math.max(force, 2);
      // the first pose lands at once: the page shows a still of exactly this pose until the 3D is ready
      if (fresh) { fresh = false; Object.assign(now, { openness: want.openness, distance: want.distance, pitch: want.pitch, yaw: want.yaw, pose: [...(want.pose ?? [0, 0, 0])], lift: want.lift ?? 0 }); force = 6; } },
    panels(inner, outer) { foldable.showPanels(inner, outer); foldable.setBlend(1); force = 6; },
    onFrame(cb) { listener = cb; },
    onPaint(cb) { painter = cb; },
    active(on) {
      if (on === running) return;
      running = on;
      last = performance.now(); force = 6;
      stage.renderer.setAnimationLoop(on ? frame : null);
    },
    canvas: stage.renderer.domElement,
  };
}

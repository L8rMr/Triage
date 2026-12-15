// Founder's Lifetime numbers (1…FOUNDERS_CAP), shared by Paddle purchases (index.js) and gift keys (beta.js).

export const foundersCap = (env) => Number(env.FOUNDERS_CAP ?? 1000);

/// The founder number for one unit of one purchase: the same slot always gets the same number (Paddle retries), and
/// nothing past the cap. KV is eventually consistent, so two purchases in the same second near the end could both
/// pass; close the Paddle price at 1,000 too (README).
export async function claimFounder(env, slot) {
  if (!env.FOUNDERS) throw new Error("No FOUNDERS KV namespace bound: can't count Founder's Lifetime keys");
  const had = await env.FOUNDERS.get(`slot:${slot}`);
  if (had) return Number(had);
  const sold = Number((await env.FOUNDERS.get("sold")) ?? 0);
  if (sold >= foundersCap(env)) return null;
  const serial = sold + 1;
  await env.FOUNDERS.put("sold", String(serial));
  await env.FOUNDERS.put(`slot:${slot}`, String(serial));
  return serial;
}


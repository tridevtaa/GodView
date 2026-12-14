// Turns a Flow image into an app icon: background out, trimmed, squared,
// sized and saved as WebP. All on a canvas in the browser.

export const DEFAULTS = { tolerance: 26, softness: 44, padding: 6, specks: true, size: 256 };

export async function toBitmap(blob) {
  return createImageBitmap(blob);
}

// The background colour: the median of the border pixels.
function borderColour(d, w, h) {
  const rs = [], gs = [], bs = [];
  const take = (x, y) => {
    const i = (y * w + x) * 4;
    rs.push(d[i]); gs.push(d[i + 1]); bs.push(d[i + 2]);
  };
  const step = Math.max(1, Math.floor(Math.max(w, h) / 400));
  for (let x = 0; x < w; x += step) { take(x, 0); take(x, h - 1); }
  for (let y = 0; y < h; y += step) { take(0, y); take(w - 1, y); }
  const med = (a) => a.sort((p, q) => p - q)[a.length >> 1];
  return [med(rs), med(gs), med(bs)];
}

// Background out. Starts from the edges and spreads through pixels close to
// the background colour, so white parts inside the icon stay. Pixels just
// past the edge get partial alpha, with the background colour taken back out
// of them so no fringe is left.
//
// A magenta background (for white objects) is keyed like a green screen: how
// magenta a pixel is (red and blue above green) sets its alpha, since a white
// edge blended with magenta is pink, far from magenta by plain distance.
// Then any pink left on the edge is taken out.
const keyOf = (r, g, b) => Math.min(r, b) - g;

function cutBackground(img, { tolerance, softness }) {
  const { data: d, width: w, height: h } = img;
  const bg = borderColour(d, w, h);
  const bgKey = keyOf(bg[0], bg[1], bg[2]);
  const chroma = bgKey > 120;
  const n = w * h;
  const dist = new Float32Array(n);
  for (let p = 0, i = 0; p < n; p++, i += 4) {
    if (chroma) {
      dist[p] = Math.max(0, bgKey - keyOf(d[i], d[i + 1], d[i + 2]));
    } else {
      const r = d[i] - bg[0], g = d[i + 1] - bg[1], b = d[i + 2] - bg[2];
      dist[p] = Math.sqrt(r * r + g * g + b * b);
    }
  }
  // 0 unseen, 1 background, 2 edge (partial)
  const state = new Uint8Array(n);
  const depth = new Uint8Array(n);
  const queue = new Int32Array(n);
  let head = 0, tail = 0;
  const hard = tolerance;
  const soft = chroma ? bgKey * 0.92 : tolerance + softness;
  const band = chroma ? 5 : 3; // how far an edge reaches, in pixels
  const seed = (p) => {
    if (state[p] || dist[p] > soft) return;
    state[p] = dist[p] <= hard ? 1 : 2;
    queue[tail++] = p;
  };
  for (let x = 0; x < w; x++) { seed(x); seed((h - 1) * w + x); }
  for (let y = 0; y < h; y++) { seed(y * w); seed(y * w + w - 1); }
  // Magenta is never part of an object, so pockets of it (inside a ring or
  // a handle) go too, not only what joins the edges.
  if (chroma) for (let p = 0; p < n; p++) if (dist[p] <= hard) seed(p);
  while (head < tail) {
    const p = queue[head++];
    const x = p % w;
    const from = state[p];
    const nd = from === 1 ? 0 : depth[p] + 1;
    if (from === 2 && nd > band) continue;
    const next = [x > 0 ? p - 1 : -1, x < w - 1 ? p + 1 : -1, p - w, p + w];
    for (const q of next) {
      if (q < 0 || q >= n || state[q]) continue;
      if (dist[q] <= hard) {
        state[q] = 1;
      } else if (dist[q] <= soft) {
        state[q] = 2;
        depth[q] = nd;
      } else continue;
      queue[tail++] = q;
    }
  }
  for (let p = 0, i = 0; p < n; p++, i += 4) {
    if (state[p] === 1) {
      d[i + 3] = 0;
    } else if (state[p] === 2) {
      const a = Math.min(1, Math.max(0, (dist[p] - hard) / (soft - hard)));
      for (let c = 0; c < 3; c++) d[i + c] = Math.max(0, Math.min(255, Math.round((d[i + c] - bg[c] * (1 - a)) / Math.max(a, 0.05))));
      d[i + 3] = Math.round(d[i + 3] * a);
    }
  }
  if (chroma) {
    // Pink left on the edge, and just inside it: red and blue down to green
    const near = new Uint8Array(n);
    for (let p = 0; p < n; p++) {
      if (state[p] !== 2 && state[p] !== 1) continue;
      const x = p % w;
      for (let dy = -2; dy <= 2; dy++)
        for (let dx = -2; dx <= 2; dx++) {
          const q = p + dy * w + dx;
          if (x + dx >= 0 && x + dx < w && q >= 0 && q < n) near[q] = 1;
        }
    }
    for (let p = 0, i = 0; p < n; p++, i += 4) {
      if (!near[p] || d[i + 3] === 0) continue;
      const extra = keyOf(d[i], d[i + 1], d[i + 2]);
      if (extra > 0) {
        d[i] -= extra;
        d[i + 2] -= extra;
      }
    }
  }
  return bg;
}

// Keeps the icon and drops what's far smaller than it: specks, sparkles, a
// corner watermark. Parts at least 1% of the biggest piece stay.
function dropSpecks(img) {
  const { data: d, width: w, height: h } = img;
  const n = w * h;
  const label = new Int32Array(n);
  const sizes = [0];
  const queue = new Int32Array(n);
  for (let s = 0; s < n; s++) {
    if (label[s] || d[s * 4 + 3] < 24) continue;
    const id = sizes.length;
    let head = 0, tail = 0, size = 0;
    label[s] = id;
    queue[tail++] = s;
    while (head < tail) {
      const p = queue[head++];
      size++;
      const x = p % w;
      const next = [x > 0 ? p - 1 : -1, x < w - 1 ? p + 1 : -1, p - w, p + w];
      for (const q of next) {
        if (q < 0 || q >= n || label[q] || d[q * 4 + 3] < 24) continue;
        label[q] = id;
        queue[tail++] = q;
      }
    }
    sizes.push(size);
  }
  const biggest = Math.max(0, ...sizes);
  const keep = sizes.map((s) => s >= biggest * 0.01);
  for (let p = 0; p < n; p++) {
    const id = label[p];
    if (id && !keep[id]) d[p * 4 + 3] = 0;
    // Faint pixels outside any kept piece (haze) go too
    if (!id && d[p * 4 + 3] < 24) d[p * 4 + 3] = 0;
  }
}

function bounds(img) {
  const { data: d, width: w, height: h } = img;
  let x0 = w, y0 = h, x1 = -1, y1 = -1;
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++)
      if (d[(y * w + x) * 4 + 3] > 8) {
        if (x < x0) x0 = x;
        if (x > x1) x1 = x;
        if (y < y0) y0 = y;
        if (y > y1) y1 = y;
      }
  return x1 < 0 ? null : { x: x0, y: y0, w: x1 - x0 + 1, h: y1 - y0 + 1 };
}

// Halves until close, then the last step: smoother than one big jump.
function scaleDown(src, size) {
  let cur = src;
  while (cur.width / 2 >= size) {
    const c = document.createElement("canvas");
    c.width = Math.round(cur.width / 2);
    c.height = Math.round(cur.height / 2);
    const x = c.getContext("2d");
    x.imageSmoothingQuality = "high";
    x.drawImage(cur, 0, 0, c.width, c.height);
    cur = c;
  }
  const out = document.createElement("canvas");
  out.width = out.height = size;
  const x = out.getContext("2d");
  x.imageSmoothingQuality = "high";
  x.drawImage(cur, 0, 0, size, size);
  return out;
}

// bitmap: the Flow image. Returns { canvas (size × size), bg: [r, g, b] }.
export function processIcon(bitmap, opts = {}) {
  const o = { ...DEFAULTS, ...opts };
  // Work at up to 1024 px: plenty for a 256 px icon, and quick
  const k = Math.min(1, 1024 / Math.max(bitmap.width, bitmap.height));
  const w = Math.round(bitmap.width * k), h = Math.round(bitmap.height * k);
  const work = document.createElement("canvas");
  work.width = w;
  work.height = h;
  const ctx = work.getContext("2d", { willReadFrequently: true });
  ctx.imageSmoothingQuality = "high";
  ctx.drawImage(bitmap, 0, 0, w, h);
  const img = ctx.getImageData(0, 0, w, h);
  const bg = cutBackground(img, o);
  if (o.specks) dropSpecks(img);
  ctx.putImageData(img, 0, 0);

  const box = bounds(img);
  if (!box) return { canvas: null, bg };
  // Square, with the padding (in %) on the longer side
  const side = Math.ceil(Math.max(box.w, box.h) / (1 - (2 * o.padding) / 100));
  const sq = document.createElement("canvas");
  sq.width = sq.height = side;
  sq.getContext("2d").drawImage(work, box.x, box.y, box.w, box.h, Math.round((side - box.w) / 2), Math.round((side - box.h) / 2), box.w, box.h);
  return { canvas: scaleDown(sq, o.size), bg };
}

export const toWebp = (canvas, quality = 0.9) => new Promise((resolve) => canvas.toBlob(resolve, "image/webp", quality));

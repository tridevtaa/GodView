// Dev server only: lets the icon studio (studio/index.html) save finished
// icons into public/icons/godview/ and keep the Flow originals in
// studio/originals/ (not in git), so they can be processed again later.
import fs from "node:fs";
import path from "node:path";

const NAME = /^[a-z0-9-]+$/;
const EXT = { "image/png": "png", "image/jpeg": "jpg", "image/webp": "webp" };

const body = (req) =>
  new Promise((resolve, reject) => {
    const parts = [];
    let size = 0;
    req.on("data", (c) => {
      size += c.length;
      if (size > 25 * 1024 * 1024) reject(new Error("too big"));
      else parts.push(c);
    });
    req.on("end", () => resolve(Buffer.concat(parts)));
    req.on("error", reject);
  });

const json = (res, code, data) => {
  res.statusCode = code;
  res.setHeader("Content-Type", "application/json");
  res.end(JSON.stringify(data));
};

export default function iconStudio() {
  let root;
  return {
    name: "godview-icon-studio",
    apply: "serve",
    configResolved(c) {
      root = c.root;
    },
    configureServer(server) {
      const icons = () => path.join(root, "public/icons/godview");
      const originals = () => path.join(root, "studio/originals");

      // /studio without the slash would get the app's own page
      server.middlewares.use((req, res, next) => {
        if (req.url === "/studio" || req.url.startsWith("/studio?")) {
          res.statusCode = 302;
          res.setHeader("Location", req.url.replace("/studio", "/studio/"));
          return res.end();
        }
        next();
      });

      // What's saved so far: { icons: { name: savedAt }, originals: { name: file } }
      server.middlewares.use("/__icon-studio/list", (req, res) => {
        const read = (dir) => (fs.existsSync(dir) ? fs.readdirSync(dir) : []);
        const out = { icons: {}, originals: {} };
        for (const f of read(icons())) if (f.endsWith(".webp")) out.icons[f.slice(0, -5)] = fs.statSync(path.join(icons(), f)).mtimeMs;
        for (const f of read(originals())) out.originals[f.replace(/\.[a-z]+$/, "")] = f;
        json(res, 200, out);
      });

      // POST ?name=calendar&kind=icon|original, body: the image
      server.middlewares.use("/__icon-studio/save", async (req, res) => {
        try {
          const url = new URL(req.url, "http://x");
          const name = url.searchParams.get("name") ?? "";
          const kind = url.searchParams.get("kind");
          if (req.method !== "POST" || !NAME.test(name)) return json(res, 400, { error: "bad request" });
          const bytes = await body(req);
          if (kind === "original") {
            const ext = EXT[req.headers["content-type"]] ?? "png";
            fs.mkdirSync(originals(), { recursive: true });
            for (const f of fs.readdirSync(originals())) if (f.replace(/\.[a-z]+$/, "") === name) fs.unlinkSync(path.join(originals(), f));
            fs.writeFileSync(path.join(originals(), `${name}.${ext}`), bytes);
            return json(res, 200, { file: `${name}.${ext}` });
          }
          fs.mkdirSync(icons(), { recursive: true });
          fs.writeFileSync(path.join(icons(), `${name}.webp`), bytes);
          json(res, 200, { path: `public/icons/godview/${name}.webp`, bytes: bytes.length });
        } catch (err) {
          json(res, 500, { error: String(err?.message ?? err) });
        }
      });
    },
  };
}

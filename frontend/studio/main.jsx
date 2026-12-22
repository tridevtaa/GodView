// Godview icon studio (dev only): http://localhost:5173/studio/
// Copy a prompt into Google Flow, copy the image Flow makes, paste it here.
// The studio takes the background out, trims and squares it, and saves a
// 256 px WebP to public/icons/godview/<name>.webp.
import "@fontsource/montserrat/400.css";
import "@fontsource/montserrat/600.css";
import "@fontsource/montserrat/700.css";
import "./studio.css";
import { createRoot } from "react-dom/client";
import { forwardRef, useCallback, useEffect, useMemo, useRef, useState } from "react";
import { GROUPS, ICONS, PROMPTS_UPDATED, STYLES, promptFor } from "./prompts.js";
import { DEFAULTS, processIcon, toBitmap, toWebp } from "./process.js";

const store = {
  get: (k, d) => {
    try {
      return JSON.parse(localStorage.getItem(`icon-studio:${k}`)) ?? d;
    } catch {
      return d;
    }
  },
  set: (k, v) => localStorage.setItem(`icon-studio:${k}`, JSON.stringify(v)),
};

const kb = (n) => `${(n / 1024).toFixed(1)} KB`;

function Studio() {
  const [style, setStyle] = useState(() => (STYLES[store.get("style")] ? store.get("style") : "smooth"));
  const [selected, setSelected] = useState(ICONS[0].name);
  const [saved, setSaved] = useState({}); // name -> savedAt
  const [originals, setOriginals] = useState({}); // name -> file
  const [copied, setCopied] = useState(null);
  const [toast, setToast] = useState("");
  const cards = useRef({});

  const refresh = useCallback(async () => {
    try {
      const r = await (await fetch("/__icon-studio/list")).json();
      setSaved(r.icons);
      setOriginals(r.originals);
    } catch {
      setToast("Couldn't reach the dev server. Is npm run dev running?");
    }
  }, []);
  useEffect(() => {
    refresh();
  }, [refresh]);
  useEffect(() => store.set("style", style), [style]);

  // Paste anywhere: the image goes to the selected icon
  const [incoming, setIncoming] = useState(null); // { name, blob, at }
  useEffect(() => {
    const onPaste = (e) => {
      const item = [...(e.clipboardData?.items ?? [])].find((i) => i.type.startsWith("image/"));
      if (!item) return;
      e.preventDefault();
      setIncoming({ name: selected, blob: item.getAsFile(), at: Date.now() });
    };
    window.addEventListener("paste", onPaste);
    return () => window.removeEventListener("paste", onPaste);
  }, [selected]);

  useEffect(() => {
    if (!toast) return;
    const t = setTimeout(() => setToast(""), 2600);
    return () => clearTimeout(t);
  }, [toast]);

  const copy = async (text, key) => {
    await navigator.clipboard.writeText(text);
    setCopied(key);
    setTimeout(() => setCopied((c) => (c === key ? null : c)), 1400);
  };

  const select = (name, scroll = false) => {
    setSelected(name);
    if (scroll) cards.current[name]?.scrollIntoView({ behavior: "smooth", block: "center" });
  };

  // After a save: on to the next icon without one
  const onSaved = (name) => {
    refresh();
    const i = ICONS.findIndex((x) => x.name === name);
    const next = [...ICONS.slice(i + 1), ...ICONS.slice(0, i)].find((x) => !(saved[x.name] >= PROMPTS_UPDATED) && x.name !== name);
    if (next) select(next.name, true);
  };

  // Saved from the current prompts (older ones are to be made again)
  const fresh = (name) => saved[name] >= PROMPTS_UPDATED;
  const done = ICONS.filter((i) => fresh(i.name)).length;

  return (
    <div className="st">
      <header className="st-head">
        <div className="st-title">
          <img src="/favicon.svg" alt="" width="34" height="34" />
          <div>
            <h1>Icon studio</h1>
            <p>
              {done} of {ICONS.length} saved
            </p>
          </div>
        </div>
        <div className="st-seg" role="tablist" aria-label="Style">
          {Object.entries(STYLES).map(([k, s]) => (
            <button key={k} role="tab" aria-selected={style === k} className={style === k ? "is-on" : ""} onClick={() => setStyle(k)} title={s.hint}>
              {s.label}
            </button>
          ))}
        </div>
      </header>

      <ol className="st-steps">
        <li>
          In Flow, pick <b>Square</b>. Copy a prompt below and generate.
        </li>
        <li>
          Copy the image you like (right click, <b>Copy image</b>) and press <kbd>⌘V</kbd> here. It goes to the highlighted icon. You can also drop a file on any icon.
        </li>
        <li>
          Check the previews, then <b>Save</b>. It goes to <code>public/icons/godview/</code>.
        </li>
      </ol>

      {done > 0 && (
        <section className="st-set" aria-label="Saved so far">
          {ICONS.filter((i) => saved[i.name]).map((i) => (
            <button key={i.name} type="button" onClick={() => select(i.name, true)} title={i.name}>
              <img src={`/icons/godview/${i.name}.webp?v=${saved[i.name]}`} alt={i.name} width="44" height="44" />
            </button>
          ))}
        </section>
      )}

      {GROUPS.map((g) => {
        const list = ICONS.filter((i) => i.group === g);
        return (
          <section key={g} className="st-group">
            <div className="st-group-head">
              <h2>
                {g} <span>{list.filter((i) => fresh(i.name)).length}/{list.length}</span>
              </h2>
              <button className="st-link" onClick={() => copy(list.map((i, n) => `${n + 1}. ${i.name}\n${promptFor(i, style)}`).join("\n\n"), `all:${g}`)}>
                {copied === `all:${g}` ? "Copied" : "Copy all prompts"}
              </button>
            </div>
            <div className="st-grid">
              {list.map((icon) => (
                <IconCard
                  key={icon.name}
                  ref={(el) => (cards.current[icon.name] = el)}
                  icon={icon}
                  prompt={promptFor(icon, style)}
                  selected={selected === icon.name}
                  onSelect={() => select(icon.name)}
                  savedAt={saved[icon.name]}
                  stale={saved[icon.name] && !fresh(icon.name)}
                  original={originals[icon.name]}
                  incoming={incoming?.name === icon.name ? incoming : null}
                  copied={copied === icon.name}
                  onCopy={() => copy(promptFor(icon, style), icon.name)}
                  onSaved={() => onSaved(icon.name)}
                  onToast={setToast}
                />
              ))}
            </div>
          </section>
        );
      })}
      {toast && <div className="st-toast">{toast}</div>}
    </div>
  );
}

const IconCard = forwardRef(function IconCard({ icon, prompt, selected, onSelect, savedAt, stale, original, incoming, copied, onCopy, onSaved, onToast }, ref) {
  const [bitmap, setBitmap] = useState(null);
  const [blob, setBlob] = useState(null); // the Flow original, as pasted
  const [opts, setOpts] = useState(() => store.get(`opts:${icon.name}`, DEFAULTS));
  const [result, setResult] = useState(null); // { url, blob, bg }
  const [saving, setSaving] = useState(false);
  const [dirty, setDirty] = useState(false);
  const [over, setOver] = useState(false);
  const [open, setOpen] = useState(false);
  const file = useRef(null);

  const take = useCallback(async (b) => {
    if (!b?.type?.startsWith("image/")) return;
    setBlob(b);
    setBitmap(await toBitmap(b));
    setDirty(true);
  }, []);

  useEffect(() => {
    if (incoming) take(incoming.blob);
  }, [incoming, take]);

  // A saved icon's original, so it can be tuned again
  useEffect(() => {
    if (!original || bitmap) return;
    fetch(`/studio/originals/${original}?v=${savedAt ?? 0}`)
      .then((r) => (r.ok ? r.blob() : null))
      .then((b) => b && (setBlob(b), toBitmap(b).then(setBitmap)))
      .catch(() => {});
  }, [original]); // eslint-disable-line react-hooks/exhaustive-deps

  useEffect(() => {
    if (!bitmap) return;
    let off = false;
    const t = setTimeout(async () => {
      const { canvas, bg } = processIcon(bitmap, opts);
      if (!canvas) return setResult(null);
      const out = await toWebp(canvas);
      if (off) return;
      setResult((r) => {
        if (r?.url) URL.revokeObjectURL(r.url);
        return { url: URL.createObjectURL(out), blob: out, bg };
      });
    }, 60);
    return () => {
      off = true;
      clearTimeout(t);
    };
  }, [bitmap, opts]);

  const set = (k, v) => {
    setOpts((o) => {
      const n = { ...o, [k]: v };
      store.set(`opts:${icon.name}`, n);
      return n;
    });
    setDirty(true);
  };

  async function save() {
    if (!result) return;
    setSaving(true);
    try {
      const put = (kind, body, type) =>
        fetch(`/__icon-studio/save?name=${icon.name}&kind=${kind}`, { method: "POST", body, headers: { "Content-Type": type } }).then((r) => {
          if (!r.ok) throw new Error();
          return r.json();
        });
      if (blob) await put("original", blob, blob.type || "image/png");
      const r = await put("icon", result.blob, "image/webp");
      setDirty(false);
      onToast(`Saved ${r.path} · ${kb(r.bytes)}`);
      onSaved();
    } catch {
      onToast("Couldn't save. Is the dev server running?");
    } finally {
      setSaving(false);
    }
  }

  const download = () => {
    const a = document.createElement("a");
    a.href = result.url;
    a.download = `${icon.name}.webp`;
    a.click();
  };

  // The original's preview, freed when it changes
  const beforeUrl = useMemo(() => (blob ? URL.createObjectURL(blob) : null), [blob]);
  useEffect(() => () => beforeUrl && URL.revokeObjectURL(beforeUrl), [beforeUrl]);

  const shown = result?.url ?? (savedAt ? `/icons/godview/${icon.name}.webp?v=${savedAt}` : null);

  return (
    <article
      ref={ref}
      className={`st-card${selected ? " is-selected" : ""}${over ? " is-over" : ""}`}
      onClick={onSelect}
      onDragOver={(e) => {
        e.preventDefault();
        setOver(true);
      }}
      onDragLeave={() => setOver(false)}
      onDrop={(e) => {
        e.preventDefault();
        setOver(false);
        onSelect();
        take(e.dataTransfer.files?.[0]);
      }}
    >
      <div className="st-card-head">
        <div>
          <h3>
            {icon.name}
            {savedAt && !dirty && (stale ? <span className="st-badge is-old">Old colours</span> : <span className="st-badge">Saved</span>)}
            {dirty && result && <span className="st-badge is-new">Not saved</span>}
          </h3>
          <p>{icon.used}</p>
        </div>
        <button
          className={`st-btn${copied ? " is-done" : ""}`}
          onClick={(e) => {
            e.stopPropagation();
            onCopy();
            onSelect();
          }}
        >
          {copied ? "Copied" : "Copy prompt"}
        </button>
      </div>

      <div className={`st-prompt${open ? " is-open" : ""}`} onClick={() => setOpen((o) => !o)} title={open ? "Show less" : "Show all"}>
        <span>{prompt}</span>
      </div>

      {!shown ? (
        <button
          type="button"
          className="st-drop"
          onClick={(e) => {
            e.stopPropagation();
            onSelect();
            file.current?.click();
          }}
        >
          <strong>{selected ? "Paste the Flow image here (⌘V)" : "Click, then paste (⌘V)"}</strong>
          <span>or drop a file, or click to choose one</span>
        </button>
      ) : (
        <div className="st-out">
          <div className="st-previews">
            <div className="st-check" title="Transparent">
              <img src={shown} alt="" />
            </div>
            <div className="st-minis">
              <div className="st-mini st-tile" title="Home tile, 60 px">
                <img src={shown} alt="" width="60" height="60" />
              </div>
              <div className="st-mini st-dark" title="On navy">
                <img src={shown} alt="" width="44" height="44" />
              </div>
              <div className="st-mini st-nav" title="Top bar, 24 px">
                <img src={shown} alt="" width="24" height="24" />
                <span>Label</span>
              </div>
            </div>
            {beforeUrl && <img className="st-before" src={beforeUrl} alt="Original" title="Original from Flow" />}
          </div>

          {bitmap && (
            <div className="st-controls" onClick={(e) => e.stopPropagation()}>
              <Slider label="Background" hint="How close to the background colour gets removed" min={4} max={90} value={opts.tolerance} onChange={(v) => set("tolerance", v)} />
              <Slider label="Edge" hint="Width of the soft edge" min={4} max={120} value={opts.softness} onChange={(v) => set("softness", v)} />
              <Slider label="Padding" hint="Space around the icon, %" min={0} max={20} value={opts.padding} onChange={(v) => set("padding", v)} />
              <label className="st-tick">
                <input type="checkbox" checked={opts.specks} onChange={(e) => set("specks", e.target.checked)} />
                Remove specks and watermarks
              </label>
            </div>
          )}

          <div className="st-actions" onClick={(e) => e.stopPropagation()}>
            {result && (
              <button className="st-btn st-primary" onClick={save} disabled={saving || (!dirty && savedAt)}>
                {saving ? "Saving…" : !dirty && savedAt ? "Saved" : `Save · ${kb(result.blob.size)}`}
              </button>
            )}
            {result && (
              <button className="st-btn" onClick={download}>
                Download
              </button>
            )}
            <button className="st-btn" onClick={() => (onSelect(), file.current?.click())}>
              Replace
            </button>
          </div>
        </div>
      )}
      <input ref={file} type="file" accept="image/*" hidden onChange={(e) => take(e.target.files?.[0])} />
    </article>
  );
});

function Slider({ label, hint, min, max, value, onChange }) {
  return (
    <label className="st-slider" title={hint}>
      <span>{label}</span>
      <input type="range" min={min} max={max} value={value} onChange={(e) => onChange(Number(e.target.value))} />
      <output>{value}</output>
    </label>
  );
}

createRoot(document.getElementById("root")).render(<Studio />);

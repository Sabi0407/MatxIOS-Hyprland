// downloads.sys.mjs — téléchargements Firefox pilotables depuis l'île
// (dynamique-island). Chargé au démarrage de Firefox par dynamique-island.cfg
// (autoconfig, voir install.sh).
//
// - État : ~/.cache/dynamique-island/firefox-downloads.json, réécrit à chaque
//   changement (au plus toutes les 0,5 s) :
//     {"pid", "items": [{"id", "name", "bytes", "total", "bps", "state",
//                        "canPause", "launch", "error"}]}
//   state = running | paused | failed | done (gardé 60 s après la fin).
// - Commandes : l'île ajoute des lignes « op<TAB>chemin » dans
//   firefox-downloads.cmd ; op = pause | resume | cancel | open.
//   « open » ouvre le fichier s'il est fini, sinon bascule « ouvrir à la fin ».

import { Downloads } from "resource://gre/modules/Downloads.sys.mjs";
import { setTimeout } from "resource://gre/modules/Timer.sys.mjs";

const DIR = Services.env.get("ISLAND_FF_DIR")
  || PathUtils.join(Services.dirsvc.get("Home", Ci.nsIFile).path, ".cache", "dynamique-island");
const STATE = PathUtils.join(DIR, "firefox-downloads.json");
const CMD = PathUtils.join(DIR, "firefox-downloads.cmd");
const KEEP_DONE = 60000;

const all = new Set();
const doneAt = new WeakMap();   // téléchargement fini pendant cette session -> instant
const failedNow = new WeakSet(); // passé en erreur pendant cette session
let dirty = true;
let started = false;

function stateOf(d) {
  if (d.succeeded) return "done";
  if (d.error) return "failed";
  if (d.stopped) return d.hasPartialData ? "paused" : "canceled";
  return "running";
}

function snapshot() {
  const now = Date.now();
  const items = [];
  for (const d of all) {
    const st = stateOf(d);
    if (st === "canceled") continue;
    if (st === "done" && !(doneAt.has(d) && now - doneAt.get(d) < KEEP_DONE)) continue;
    // Vieille erreur restaurée d'une session précédente, non reprenable : ignorée.
    if (st === "failed" && !d.hasPartialData && !failedNow.has(d)) continue;
    items.push({
      id: d.target.path,
      name: PathUtils.filename(d.target.path),
      bytes: d.currentBytes,
      total: d.hasProgress ? d.totalBytes : 0,
      bps: st === "running" ? Math.round(d.speed || 0) : 0,
      state: st,
      canPause: st === "running" && d.hasPartialData,
      launch: !!d.launchWhenSucceeded,
      error: d.error ? (d.error.message || "Erreur") : "",
    });
  }
  return { pid: Services.appinfo.processID, items };
}

/** Le plus récent des téléchargements vers ce chemin (une ancienne entrée
 *  annulée du même nom peut rester dans la liste). */
function find(id) {
  let best = null;
  for (const d of all)
    if (d.target.path === id && (!best || d.startTime > best.startTime)) best = d;
  return best;
}

function run(op, id) {
  const d = find(id);
  if (!d) return;
  if (op === "pause" && !d.stopped) {
    d.tryToKeepPartialData = true;
    d.cancel().catch(() => {});
  } else if (op === "resume" && d.stopped && !d.succeeded) {
    d.start().catch(() => {});
  } else if (op === "cancel" && !d.succeeded) {
    d.cancel().catch(() => {}).finally(() => d.removePartialData().catch(() => {}));
  } else if (op === "open") {
    if (d.succeeded) d.launch().catch(() => {});
    else d.launchWhenSucceeded = !d.launchWhenSucceeded;
  }
  dirty = true;
}

async function readCommands() {
  if (!(await IOUtils.exists(CMD))) return;
  const work = CMD + ".work";
  await IOUtils.move(CMD, work);   // l'île peut écrire pendant la lecture
  const txt = await IOUtils.readUTF8(work);
  await IOUtils.remove(work);
  for (const line of txt.split("\n")) {
    const tab = line.indexOf("\t");
    if (tab > 0) run(line.slice(0, tab), line.slice(tab + 1));
  }
}

async function loop() {
  try {
    await readCommands();
  } catch (e) {}
  try {
    // Un « done » expire au bout de KEEP_DONE : réécrire de temps en temps.
    if (dirty || [...all].some(d => doneAt.has(d))) {
      dirty = false;
      await IOUtils.writeUTF8(STATE, JSON.stringify(snapshot()), { tmpPath: STATE + ".tmp" });
    }
  } catch (e) {}
  setTimeout(loop, 500);
}

export async function start() {
  if (started) return;
  started = true;
  await IOUtils.makeDirectory(DIR, { ignoreExisting: true });
  const list = await Downloads.getList(Downloads.ALL);
  await list.addView({
    onDownloadAdded(d) { all.add(d); dirty = true; },
    onDownloadChanged(d) {
      if (d.succeeded && !doneAt.has(d)) doneAt.set(d, Date.now());
      if (d.error) failedNow.add(d);
      dirty = true;
    },
    onDownloadRemoved(d) { all.delete(d); dirty = true; },
  });
  loop();
}

/*
 * livedrop notice board server
 * ----------------------------
 * What it does: the comms board (posts, replies, events, check-ins, map
 *               pins) and the files list, with open moderation.
 * How it fits:  Caddy (the front door) forwards /board/api/posts here.
 *               The board page (site/board.html) calls that URL with fetch().
 * Storage:      one JSON file, /data/posts.json inside the container,
 *               which is /srv/drop/board/posts.json on the Pi.
 * Dependencies: none. Only Node's built-in 'http' and 'fs' modules.
 *
 * API (the "menu" this server offers):
 *   GET  /board/api/posts   -> JSON list of posts, newest first, each with
 *                              its replies. The X-Now header carries this
 *                              node's clock, so pages can say "5 min ago"
 *                              even when a phone's clock disagrees.
 *   POST /board/api/posts   -> body {"text", "type"?, "when"?, "place"?}
 *                              type: note | need | offer | event | notice
 *                              when: "2026-12-24" or "2026-12-24T18:30"
 *                                    (required for events)
 *                              place: {"lat", "lon"}, a map pin
 *   POST /board/api/posts/ID/flag -> one flag per visitor per post;
 *                              at FOLD_AT flags the post is folded (hidden
 *                              behind "show anyway", never deleted)
 *   POST /board/api/posts/ID/replies -> body {"text"}; one level of replies
 *   POST /board/api/posts/ID/replies/RID/flag -> flags fold a reply too
 *   GET  /board/api/checkins -> "I'm OK" check-ins from the last few days
 *   POST /board/api/checkins -> body {"name", "status"}
 *   POST /board/api/checkins/ID/flag -> 3 flags hide a check-in
 *   GET  /board/api/log     -> public moderation log, newest first
 *   GET  /board/api/files?dir=music -> one folder of Media: its subfolders
 *                              and files, with flag counts (no dir = top)
 *   GET  /board/api/files?q=song    -> search all of Media by name
 *   POST /board/api/files/flag -> body {"name": "..."}; at FOLD_AT flags the
 *                              file is withdrawn to /drop/folded (not deleted)
 *
 * Uploads publish themselves: every 30 s, finished uploads move from
 * /drop/uploads to /drop/media/uploads, and each move is logged.
 *
 * Moderation is open: visitors flag, flags fold, and every fold is written
 * to a log anyone can read. Nothing is deleted automatically.
 * To restore or remove a post by hand (until steward tools exist), edit
 * posts.json over SSH and restart:  docker compose restart board
 */

const http = require('http');   // built-in web server
const path = require('path');   // built-in file path helpers
const fs = require('fs');       // built-in file reading and writing

// ---- Settings: change these and restart the container ----------------
const DROP = process.env.DROP_DIR || '/drop';     // the drop drive
const DATA = process.env.BOARD_DATA || DROP + '/board';  // folder for saved files
const UPLOADS = DROP + '/uploads';  // copyparty writes visitor uploads here
const MEDIA = DROP + '/media';      // public files (Caddy serves /media)
const FOLDED = DROP + '/folded';    // withdrawn files, NOT served
const PUBLISHED = MEDIA + '/uploads'; // where visitor uploads land, so they
                                      // don't crowd the top of Media
const SETTLE_MS = 60 * 1000;        // an upload must sit unchanged this long
                                    // before publishing (so half-finished
                                    // uploads are never published)
const FILE = DATA + '/posts.json';   // where posts are saved (container path)
const LOG_FILE = DATA + '/log.json'; // public moderation log
const FOLD_AT = 3;                 // flags needed to fold a post
const LOG_KEEP = 500;              // max log entries kept
const MAX_LEN = 280;               // max characters per post
const KEEP = 200;                  // max posts kept; oldest drop off
const MAX_BODY = 4000;             // max request size in characters, so a
                                   // visitor can't send a giant request
const TYPES = ['note', 'need', 'offer', 'event', 'notice'];  // kinds of post
const MAX_REPLIES = 50;            // replies kept per post
const CHECKIN_FILE = DATA + '/checkins.json';
const CHECKIN_DAYS = 3;            // check-ins disappear after this many days
const NAME_LEN = 40;               // max characters in a check-in name
const STATUS_LEN = 140;            // max characters in a check-in status
const KEEP_CHECKINS = 500;         // hard cap, whatever their age

// ---- Load existing posts once, at startup ------------------------------
// Posts live in memory (the 'posts' array) while the server runs; the file
// is only for surviving restarts. If the file is missing (first run) or
// unreadable, start with an empty board instead of crashing.
let posts = [];
try {
  posts = JSON.parse(fs.readFileSync(FILE, 'utf8'));
} catch {
  posts = [];
}

let log = [];
try {
  log = JSON.parse(fs.readFileSync(LOG_FILE, 'utf8'));
} catch {
  log = [];
}

// Check-ins: "I'm OK" notes that expire. Each is its own entry: a new
// check-in never replaces an older one, because with no accounts anyone
// could otherwise overwrite someone else's status by typing their name.
let checkins = [];
try {
  checkins = JSON.parse(fs.readFileSync(CHECKIN_FILE, 'utf8'));
} catch {
  checkins = [];
}

// IDs come from the clock (milliseconds), nudged up by one when two
// things arrive in the same millisecond, so no two ever match.
let lastId = 0;
for (const p of posts) {
  lastId = Math.max(lastId, p.id || 0, ...(p.replies || []).map(r => r.id || 0));
}
for (const c of checkins) lastId = Math.max(lastId, c.id || 0);
function newId() {
  lastId = Math.max(Date.now(), lastId + 1);
  return lastId;
}

// Who has flagged what, kept in memory only (never written to disk), so
// no visitor addresses are stored. It resets on restart, which is a fair
// trade: one person can't flag the same post twice in a session, and the
// node keeps no record of who visited.
const flaggedBy = new Set();

// Flag counts for files, saved so they survive restarts. Keyed by the
// file's path inside Media, e.g. "music/song.mp3".
let fileFlags = {};
try {
  fileFlags = JSON.parse(fs.readFileSync(DATA + '/fileflags.json', 'utf8'));
} catch {
  fileFlags = {};
}
for (const d of [MEDIA, FOLDED, PUBLISHED]) fs.mkdirSync(d, { recursive: true });

// ---- Save posts safely -------------------------------------------------
// Writing straight into posts.json is risky: if power is cut halfway,
// the file is half-written and the whole board is lost.
// The fix: write a temporary file first, then rename it over the real one.
// On Linux a rename is atomic (all-or-nothing): the file is always either
// the complete old board or the complete new one, never a mix.
function writeJSON(file, data) {
  fs.writeFileSync(file + '.tmp', JSON.stringify(data));
  fs.renameSync(file + '.tmp', file);
}
function save() { writeJSON(FILE, posts); }

// Collect a request body, then hand the parsed JSON to 'done'.
function readBody(req, done) {
  let body = '';
  req.on('data', c => { body += c; if (body.length > MAX_BODY) req.destroy(); });
  req.on('end', () => { let data = {}; try { data = JSON.parse(body); } catch {} done(data); });
}

// The visitor's address, as passed along by Caddy (see the flag route).
function visitor(req) {
  return String(req.headers['x-forwarded-for'] || req.socket.remoteAddress)
    .split(',')[0].trim();
}

// ---- Checking what visitors send ---------------------------------------
// The pages limit lengths too, but anyone can send requests directly, so
// every rule is checked here, where it can't be skipped.
function cleanText(value, max) {
  const t = String(value || '').trim();
  return t && t.length <= max ? t : null;
}
// A date, optionally with a time: 2026-12-24 or 2026-12-24T18:30
function cleanWhen(value) {
  const w = String(value || '').trim();
  return /^\d{4}-\d{2}-\d{2}(T\d{2}:\d{2})?$/.test(w) ? w : null;
}
// A map pin: real coordinates, rounded to about a metre
function cleanPlace(value) {
  if (!value || typeof value !== 'object') return null;
  const lat = Number(value.lat), lon = Number(value.lon);
  if (!Number.isFinite(lat) || !Number.isFinite(lon) || Math.abs(lat) > 90 || Math.abs(lon) > 180) return null;
  return { lat: Math.round(lat * 1e5) / 1e5, lon: Math.round(lon * 1e5) / 1e5 };
}

// One flag per visitor per thing, remembered in memory only
function firstFlag(key) {
  if (flaggedBy.has(key)) return false;
  if (flaggedBy.size > 20000) flaggedBy.clear();     // keep memory bounded
  flaggedBy.add(key);
  return true;
}

// Check-ins older than CHECKIN_DAYS are dropped for good
function pruneCheckins() {
  const cutoff = Date.now() - CHECKIN_DAYS * 24 * 3600 * 1000;
  const before = checkins.length;
  checkins = checkins.filter(c => Date.parse(c.at) > cutoff).slice(0, KEEP_CHECKINS);
  if (checkins.length !== before) writeJSON(CHECKIN_FILE, checkins);
}

function send(res, code, body, type) {
  res.writeHead(code, type ? { 'Content-Type': type } : {});
  res.end(body);
}

// Pick a name that doesn't overwrite anything: song.mp3 -> song (2).mp3
function freeName(dir, name) {
  const ext = path.extname(name), base = name.slice(0, name.length - ext.length);
  let target = path.join(dir, name), n = 2;
  while (fs.existsSync(target)) target = path.join(dir, base + ' (' + n++ + ')' + ext);
  return target;
}

// Turn a visitor-supplied name into a real path, but only if it stays
// inside Media. Without this, a name like "../board/posts.json" could
// reach files outside the public folder (a "path traversal").
function inMedia(rel) {
  const full = path.resolve(MEDIA, String(rel || ''));
  return full.startsWith(path.resolve(MEDIA) + path.sep) ? full : null;
}

// ---- Auto-publish uploads ---------------------------------------------
// Anyone can use, change and copy livedrop, so uploads go public without
// review. The community flags anything that shouldn't be there.
function publish() {
  let names = [];
  try { names = fs.readdirSync(UPLOADS); } catch { return; }
  for (const name of names) {
    // Skip hidden files and uploads still in progress (copyparty is
    // believed to add .PARTIAL while uploading; the settle time covers
    // anything else).
    if (name.startsWith('.') || name.endsWith('.PARTIAL')) continue;
    const src = path.join(UPLOADS, name);
    let st;
    try { st = fs.statSync(src); } catch { continue; }
    if (Date.now() - st.mtimeMs < SETTLE_MS) continue;
    const dest = freeName(PUBLISHED, name);
    try {
      fs.renameSync(src, dest);   // a move, not a copy: instant, same disk
      addLog({ action: 'published', file: 'uploads/' + path.basename(dest), reason: 'visitor upload' });
    } catch (e) {
      console.error('publish failed:', name, e.code);
    }
  }
}
setInterval(publish, 30 * 1000);

// List Media's files (into subfolders too), with flag counts.
function listFiles(dir = MEDIA, prefix = '', out = []) {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    if (e.name.startsWith('.') || out.length >= 2000) continue;
    const rel = prefix + e.name;
    const full = path.join(dir, e.name);
    if (e.isDirectory()) listFiles(full, rel + '/', out);
    else if (e.isFile()) out.push({ name: rel, size: fs.statSync(full).size, flags: fileFlags[rel] || 0 });
  }
  return out;
}

// One folder of Media at a time: subfolders first, then files.
// Showing one level keeps big collections readable on a phone.
function listDir(rel) {
  rel = String(rel || '').replace(/^\/+|\/+$/g, '');   // trim slashes
  const dir = rel ? inMedia(rel) : path.resolve(MEDIA);
  if (!dir || !fs.existsSync(dir) || !fs.statSync(dir).isDirectory()) return null;
  const folders = [], files = [];
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    if (e.name.startsWith('.')) continue;
    const p = (rel ? rel + '/' : '') + e.name;
    const full = path.join(dir, e.name);
    if (e.isDirectory()) {
      let count = 0;
      try { count = fs.readdirSync(full).filter(n => !n.startsWith('.')).length; } catch {}
      folders.push({ name: e.name, path: p, count });
    } else if (e.isFile()) {
      const st = fs.statSync(full);
      files.push({ name: e.name, path: p, size: st.size, mtime: st.mtimeMs, flags: fileFlags[p] || 0 });
    }
  }
  // "numeric" sorts track 2 before track 10, the way people expect
  const byName = (a, b) => a.name.localeCompare(b.name, undefined, { numeric: true });
  folders.sort(byName);
  // Uploads read best newest-first; everything else alphabetically
  files.sort(rel === 'uploads' ? (a, b) => b.mtime - a.mtime : byName);
  return { dir: rel, folders, files };
}

// Every moderation action goes here, so anyone can check the moderators.
function addLog(entry) {
  log.unshift({ at: new Date().toISOString(), ...entry });
  log = log.slice(0, LOG_KEEP);
  writeJSON(LOG_FILE, log);
}

// ---- Handle each incoming request -------------------------------------
// This function runs once per request. 'req' is what the visitor's phone
// sent; 'res' is the reply being built.
http.createServer((req, res) => {

  // ---- Public moderation log ----
  if (req.url === '/board/api/log' && req.method === 'GET') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    return res.end(JSON.stringify(log));
  }

  // The URL may carry a query (?dir=... or ?q=...), so routes compare
  // the path only.
  const url = new URL(req.url, 'http://livedrop');
  const route = url.pathname;

  // ---- Flag a post: /board/api/posts/<id>/flag ----
  // The regular expression pulls the post's number out of the URL.
  const flag = route.match(/^\/board\/api\/posts\/(\d+)\/flag$/);
  if (flag && req.method === 'POST') {
    const id = Number(flag[1]);
    const post = posts.find(p => p.id === id);
    if (!post) return send(res, 404, 'No such post.');
    // Who is flagging? Every request reaches this server from Caddy, which
    // passes the visitor's real address along (see visitor()).
    if (!firstFlag(id + ' ' + visitor(req))) return send(res, 200, 'Already flagged.');
    post.flags = (post.flags || 0) + 1;
    if (!post.hidden && post.flags >= FOLD_AT) {
      post.hidden = true;                             // folded, not deleted
      addLog({ postId: id, action: 'folded', reason: FOLD_AT + ' community flags' });
    }
    save();
    return send(res, 200, 'Flagged. Thank you.');
  }

  // ---- Reply to a post: /board/api/posts/<id>/replies ----
  const reply = route.match(/^\/board\/api\/posts\/(\d+)\/replies$/);
  if (reply && req.method === 'POST') {
    return readBody(req, (data) => {
      const post = posts.find(p => p.id === Number(reply[1]));
      if (!post) return send(res, 404, 'No such post.');
      const text = cleanText(data.text, MAX_LEN);
      if (!text) return send(res, 400, `Replies need 1 to ${MAX_LEN} characters.`);
      post.replies = post.replies || [];
      if (post.replies.length >= MAX_REPLIES) return send(res, 400, 'This post has all the replies it can hold.');
      post.replies.push({ id: newId(), at: new Date().toISOString(), text });   // oldest first
      save();
      send(res, 201, 'ok');
    });
  }

  // ---- Flag a reply: /board/api/posts/<id>/replies/<rid>/flag ----
  const rflag = route.match(/^\/board\/api\/posts\/(\d+)\/replies\/(\d+)\/flag$/);
  if (rflag && req.method === 'POST') {
    const post = posts.find(p => p.id === Number(rflag[1]));
    const r = post && (post.replies || []).find(x => x.id === Number(rflag[2]));
    if (!r) return send(res, 404, 'No such reply.');
    if (!firstFlag('reply ' + r.id + ' ' + visitor(req))) return send(res, 200, 'Already flagged.');
    r.flags = (r.flags || 0) + 1;
    if (!r.hidden && r.flags >= FOLD_AT) {
      r.hidden = true;
      addLog({ postId: post.id, replyId: r.id, action: 'folded', reason: FOLD_AT + ' community flags' });
    }
    save();
    return send(res, 200, 'Flagged. Thank you.');
  }

  // ---- Check-ins: GET the recent ones, POST a new one ----
  if (route === '/board/api/checkins' && req.method === 'GET') {
    pruneCheckins();
    res.setHeader('X-Now', new Date().toISOString());
    return send(res, 200, JSON.stringify(checkins.filter(c => !c.hidden)), 'application/json');
  }
  if (route === '/board/api/checkins' && req.method === 'POST') {
    return readBody(req, (data) => {
      const name = cleanText(data.name, NAME_LEN);
      const status = cleanText(data.status, STATUS_LEN);
      if (!name || !status) {
        return send(res, 400, `A check-in needs a name (up to ${NAME_LEN} characters) and a status (up to ${STATUS_LEN}).`);
      }
      pruneCheckins();
      checkins.unshift({ id: newId(), at: new Date().toISOString(), name, status });   // newest first
      checkins = checkins.slice(0, KEEP_CHECKINS);
      writeJSON(CHECKIN_FILE, checkins);
      send(res, 201, 'ok');
    });
  }
  const cflag = route.match(/^\/board\/api\/checkins\/(\d+)\/flag$/);
  if (cflag && req.method === 'POST') {
    const c = checkins.find(x => x.id === Number(cflag[1]));
    if (!c) return send(res, 404, 'No such check-in.');
    if (!firstFlag('checkin ' + c.id + ' ' + visitor(req))) return send(res, 200, 'Already flagged.');
    c.flags = (c.flags || 0) + 1;
    if (!c.hidden && c.flags >= FOLD_AT) {
      // Hidden outright, not folded: a check-in carries a name, so a fake
      // or cruel one shouldn't stay one tap away. It still expires on time.
      c.hidden = true;
      addLog({ checkinId: c.id, action: 'hidden', reason: FOLD_AT + ' community flags' });
    }
    writeJSON(CHECKIN_FILE, checkins);
    return send(res, 200, 'Flagged. Thank you.');
  }

  // ---- Files in Media, with flag counts ----
  if (route === '/board/api/files' && req.method === 'GET') {
    const q = (url.searchParams.get('q') || '').trim().toLowerCase();
    let result;
    if (q) {
      // Search: every file whose path contains the words, up to 200
      const hits = listFiles().filter(f => f.name.toLowerCase().includes(q)).slice(0, 200);
      result = { dir: null, query: q, folders: [],
                 files: hits.map(f => ({ name: f.name, path: f.name, size: f.size, flags: f.flags })) };
    } else {
      result = listDir(url.searchParams.get('dir'));
      if (!result) { res.writeHead(404); return res.end('No such folder.'); }
    }
    res.writeHead(200, { 'Content-Type': 'application/json' });
    return res.end(JSON.stringify(result));
  }

  // ---- Flag a file ----
  if (route === '/board/api/files/flag' && req.method === 'POST') {
    return readBody(req, (data) => {
      const rel = String(data.name || '');
      const full = inMedia(rel);
      if (!full || !fs.existsSync(full)) { res.writeHead(404); return res.end('No such file.'); }

      if (!firstFlag('file ' + rel + ' ' + visitor(req))) return send(res, 200, 'Already flagged.');

      fileFlags[rel] = (fileFlags[rel] || 0) + 1;
      if (fileFlags[rel] >= FOLD_AT) {
        // Files are withdrawn, not just folded: a post is a few words,
        // but a file can be anything. It moves to /drop/folded, which is
        // never served, and only someone at the node can bring it back.
        fs.renameSync(full, freeName(FOLDED, path.basename(rel)));
        delete fileFlags[rel];
        addLog({ action: 'withdrawn', file: rel, reason: FOLD_AT + ' community flags' });
      }
      writeJSON(DATA + '/fileflags.json', fileFlags);
      res.writeHead(200);
      res.end('Flagged. Thank you.');
    });
  }

  // Anything other than the posts list gets "404 Not Found".
  if (route !== '/board/api/posts') return send(res, 404, '');

  // GET = "show me the posts". Reply with the whole list as JSON.
  if (req.method === 'GET') {
    res.setHeader('X-Now', new Date().toISOString());
    return send(res, 200, JSON.stringify(posts), 'application/json');
  }

  // POST = "add my post". readBody collects the pieces of the request,
  // then hands over the parsed JSON.
  if (req.method === 'POST') {
    return readBody(req, (data) => {
      // The server check. The page also limits length (maxlength="280"),
      // but anyone can bypass a web page and send requests directly.
      // Only checks on the server can't be bypassed: never trust the client.
      const text = cleanText(data.text, MAX_LEN);
      if (!text) return send(res, 400, `Posts need 1 to ${MAX_LEN} characters.`);
      const type = TYPES.includes(data.type) ? data.type : 'note';
      const when = cleanWhen(data.when);
      if (type === 'event' && !when) return send(res, 400, 'Events need a date.');
      const place = cleanPlace(data.place);

      // Newest first: unshift adds to the front of the list. Optional
      // fields are only stored when present, so old posts and new ones
      // read the same way.
      const post = { id: newId(), at: new Date().toISOString(), type, text };
      if (when && type === 'event') post.when = when;
      if (place) post.place = place;
      posts.unshift(post);
      posts = posts.slice(0, KEEP);     // trim to the newest KEEP posts
      save();
      send(res, 201, JSON.stringify({ id: post.id }), 'application/json');   // 201 = "created"
    });
  }

  // Any other method (PUT, DELETE, ...) isn't supported.
  res.writeHead(405);   // 405 = "method not allowed"
  res.end();

}).listen(3000);   // listen on port 3000 inside the Docker network only;
                   // visitors never reach it directly, only through Caddy

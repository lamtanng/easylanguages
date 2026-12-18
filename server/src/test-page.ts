// A single self-contained page for trying the lesson flow in any browser,
// including Safari on an iPhone through the tunnel. It is a test client for the
// HTTP API, not the app: it has no storage beyond a token in localStorage.
//
// The lesson opens like a photo viewer: the picture fills the screen and a
// sheet slides over it. The sheet has one page per object (swipe sideways) and
// a second tab with the paragraph; tapping a phrase in the paragraph jumps to
// its object. The picture moves up when the sheet would cover the chosen dot.
//
// Written without backticks or template placeholders so it can live in a raw
// template string. All text from the server (words, phrases, sentences) is put
// on the page with textContent, never as HTML.
export const TEST_PAGE_HTML = String.raw`<!doctype html>
<html lang="vi">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>Easy Languages - trang test</title>
<style>
  :root { --ink:#1f3a2f; --muted:#4f5b54; --green:#244a3c; --orange:#b65b32; --bg:#f6f3ea; --card:#fff; --line:#e2ddcf; --tint:#f1f5f1; }
  * { box-sizing: border-box; }
  body { margin:0; background:var(--bg); color:var(--ink); font:16px/1.5 system-ui,-apple-system,Segoe UI,Roboto,sans-serif; }
  main { max-width:720px; margin:0 auto; padding:16px 16px 64px; }
  h1 { font-size:22px; margin:8px 0 4px; }
  h1 small { font-weight:400; color:var(--muted); font-size:14px; }
  .muted { color:var(--muted); font-size:14px; }
  .row { display:flex; gap:10px; flex-wrap:wrap; margin:12px 0; }
  button, .btn { appearance:none; border:0; border-radius:999px; background:var(--green); color:#fff; font:inherit; font-weight:700; padding:11px 18px; cursor:pointer; text-align:center; }
  .btn.alt, button.alt { background:#fff; color:var(--green); border:1.5px solid var(--green); }
  button.small { padding:6px 14px; font-size:14px; }
  button:disabled { opacity:.5; cursor:default; }
  .card { background:var(--card); border:1px solid var(--line); border-radius:16px; padding:14px 16px; margin:12px 0; }
  .error { background:#fdecea; border-color:#f3b8b0; color:#7a2318; }
  .notice { background:#eef5f0; }
  .shot { border-radius:16px; overflow:hidden; background:#ddd; }
  .shot img { display:block; width:100%; height:auto; }
  .spin { display:inline-block; width:14px; height:14px; border:2px solid var(--line); border-top-color:var(--green); border-radius:50%; animation:s 0.8s linear infinite; vertical-align:-2px; margin-right:8px; }
  @keyframes s { to { transform:rotate(360deg); } }
  [hidden] { display:none !important; }

  /* ---- the viewer: the photo fills the screen, the sheet slides over it ---- */
  #viewer { position:fixed; inset:0; background:#0e1511; z-index:20; overflow:hidden; }
  #stage { position:absolute; left:0; top:0; width:0; height:0; transition:left .28s ease, top .28s ease, width .28s ease, height .28s ease; }
  #viewer.dragging #stage { transition:none; }
  #stage { transition:left .28s ease, top .28s ease, width .28s ease, height .28s ease, opacity .28s ease; }
  #viewer.reading #stage { opacity:.35; }
  #viewer.reading .tag, #viewer.reading .dot, #viewer.reading #lines { display:none; }
  #photo { position:absolute; inset:0; width:100%; height:100%; display:block; }
  #lines { position:absolute; inset:0; pointer-events:none; overflow:visible; }
  .tag { position:absolute; height:30px; line-height:27px; padding:0 10px; border:1.5px solid #fff; border-radius:15px; background:rgba(36,74,60,.94); color:#fff; font-size:14px; font-weight:700; white-space:nowrap; overflow:hidden; text-overflow:ellipsis; box-shadow:0 0 5px rgba(0,0,0,.4); }
  .tag.active { background:rgba(182,91,50,.94); border-width:2px; }
  .dot { position:absolute; width:44px; height:44px; margin:-22px 0 0 -22px; background:transparent; padding:0; border-radius:50%; }
  #topbar { position:absolute; left:0; right:0; top:0; display:flex; align-items:center; gap:8px; padding:calc(env(safe-area-inset-top) + 8px) 12px 18px; z-index:30; pointer-events:none; background:linear-gradient(rgba(14,21,17,.85), rgba(14,21,17,0)); }
  #topbar > * { pointer-events:auto; }
  .round { background:rgba(14,21,17,.66); color:#fff; padding:8px 14px; font-size:14px; -webkit-backdrop-filter:blur(6px); backdrop-filter:blur(6px); }
  #info { flex:1; min-width:0; color:#fff; font-size:12px; text-align:center; text-shadow:0 1px 3px rgba(0,0,0,.8); pointer-events:none; white-space:nowrap; overflow:hidden; text-overflow:ellipsis; }
  #sheet { position:absolute; left:50%; bottom:0; transform:translateX(-50%); width:100%; max-width:680px; height:310px; background:#fff; border-radius:22px 22px 0 0; box-shadow:0 -10px 34px rgba(0,0,0,.4); display:flex; flex-direction:column; z-index:25; transition:height .28s ease; }
  #viewer.dragging #sheet { transition:none; }
  #grab { flex:none; height:26px; display:flex; align-items:center; justify-content:center; touch-action:none; cursor:grab; }
  #grab span { width:44px; height:5px; border-radius:3px; background:#c3ccc6; }
  #tabs { flex:none; display:flex; gap:8px; padding:0 16px 6px; }
  .tab { flex:1; background:var(--tint); color:var(--ink); border-radius:12px; padding:8px 0; font-size:15px; }
  .tab.on { background:var(--green); color:#fff; }
  #body { flex:1; min-height:0; position:relative; }
  #phrasesView, #paraView { position:absolute; inset:0; }
  #pagerBar { position:absolute; left:0; right:0; top:0; height:30px; display:none; align-items:center; justify-content:space-between; padding:0 16px; color:var(--muted); font-size:13px; font-weight:700; }
  .arrow { padding:0 14px; height:26px; background:var(--tint); color:var(--ink); font-size:18px; line-height:1; }
  #pages { position:absolute; left:0; right:0; top:0; bottom:0; display:flex; overflow-x:auto; overflow-y:hidden; scroll-snap-type:x mandatory; scrollbar-width:none; -webkit-overflow-scrolling:touch; }
  #pages::-webkit-scrollbar { display:none; }
  .page { flex:0 0 100%; scroll-snap-align:center; overflow-y:auto; padding:2px 16px calc(env(safe-area-inset-bottom) + 18px); }
  .word { display:flex; align-items:center; gap:10px; flex-wrap:wrap; }
  .word b { font-size:21px; font-weight:800; }
  .ipa { color:var(--muted); font-size:14px; }
  .pcard { display:flex; align-items:center; gap:10px; background:var(--tint); border-radius:14px; padding:9px 8px 9px 14px; margin:7px 0; cursor:pointer; }
  .pcard .t { flex:1; min-width:0; }
  .pcard .en { font-size:20px; font-weight:800; line-height:1.25; }
  .pcard .vi { font-size:16px; line-height:1.35; }
  .pcard .flag { font-size:12px; font-weight:700; color:#2f6b4f; }
  .pcard .play { flex:none; width:46px; height:46px; border-radius:50%; background:var(--green); color:#fff; display:flex; align-items:center; justify-content:center; font-size:16px; }
  .cnt { margin-left:auto; color:var(--muted); font-size:13px; font-weight:700; }
  @media (hover:hover) and (pointer:fine) { #pagerBar { display:flex; } #pages { top:30px; } .cnt { display:none; } }
  #paraView { overflow-y:auto; padding:0 16px calc(env(safe-area-inset-bottom) + 24px); }
  #paragraph { font-size:19px; line-height:1.6; margin:6px 0 10px; }
  strong.focus { background:#fff1c2; font-weight:800; padding:1px 3px; border-radius:4px; cursor:pointer; }
  details { margin-top:10px; }
  pre { white-space:pre-wrap; word-break:break-word; font-size:12px; background:#f0ece0; padding:10px; border-radius:10px; max-height:240px; overflow:auto; }
</style>
</head>
<body>
<main id="home">
  <h1>Easy Languages <small>trang test</small></h1>
  <p class="muted" id="quota">Đang kiểm tra lượt tạo bài...</p>

  <section id="pick">
    <div class="row">
      <label class="btn">Chụp ảnh<input id="cam" type="file" accept="image/*" capture="environment" hidden></label>
      <label class="btn alt">Chọn ảnh có sẵn<input id="lib" type="file" accept="image/*" hidden></label>
    </div>
    <div id="previewBox" hidden>
      <div class="shot"><img id="preview" alt="Ảnh đã chọn"></div>
      <p class="muted notice card">Ảnh này sẽ được gửi tới dịch vụ AI để nhận diện đồ vật khi bạn nhấn "Tạo bài học". Vị trí GPS trong ảnh bị xóa trước khi gửi. Không nhận diện danh tính người trong ảnh.</p>
      <div class="row"><button id="go">Tạo bài học</button></div>
    </div>
  </section>

  <section id="status" hidden></section>
</main>

<div id="viewer" hidden>
  <div id="stage"><img id="photo" alt="Ảnh bài học"><svg id="lines"></svg></div>
  <div id="topbar">
    <button id="back" class="round">‹ Ảnh khác</button>
    <div id="info"></div>
    <button id="eye" class="round">Nhãn: tất cả</button>
  </div>
  <div id="sheet">
    <div id="grab"><span></span></div>
    <div id="tabs">
      <button id="tabPhrases" class="tab on">Cụm từ</button>
      <button id="tabPara" class="tab">Đoạn văn</button>
    </div>
    <div id="body">
      <div id="phrasesView">
        <div id="pagerBar"><button id="prev" class="arrow" aria-label="Đồ vật trước">‹</button><span id="count" class="muted"></span><button id="next" class="arrow" aria-label="Đồ vật sau">›</button></div>
        <div id="pages"></div>
      </div>
      <div id="paraView" hidden>
        <div class="row" style="margin:4px 0 0">
          <button class="small" id="readAll">Nghe cả đoạn</button>
          <label class="muted" style="align-self:center"><input type="checkbox" id="slow"> Đọc chậm</label>
        </div>
        <div id="stale" class="muted" hidden>Đoạn văn cần cập nhật vì đã bỏ đồ vật. <button class="small" id="regen">Tạo lại đoạn văn</button></div>
        <div id="paragraph"></div>
        <p class="muted" style="margin:0">Chạm một cụm in đậm để xem đồ vật của nó.</p>
        <details><summary class="muted">Bản dịch và IPA</summary><div id="translation"></div></details>
        <details><summary class="muted">Dữ liệu JSON thô</summary><pre id="raw"></pre></details>
      </div>
    </div>
  </div>
</div>
<script>
(function () {
  'use strict';
  var TOKEN_KEY = 'easylang_token';
  var MAX_EDGE = 1600;
  var LABEL_H = 30, GAP = 6, DOT_R = 8, EDGE = 4, GAPS = [GAP, 18, 32, 50];
  var TOP_SAFE = 56;
  var $ = function (id) { return document.getElementById(id); };
  var state = {
    blob: null, previewUrl: null, requestId: null, lesson: null, selected: null, removed: {}, stale: false, timer: null,
    tab: 'phrases', sheet: 'peek', tagMode: 0, imgW: 0, imgH: 0, fit: null, lock: false, ms: 0, models: []
  };

  // ---------------------------------------------------------------- helpers
  function randomId() {
    var a = new Uint8Array(12);
    crypto.getRandomValues(a);
    return Array.prototype.map.call(a, function (b) { return ('0' + b.toString(16)).slice(-2); }).join('');
  }
  function el(tag, text, className) {
    var e = document.createElement(tag);
    if (text !== undefined) e.textContent = text;
    if (className) e.className = className;
    return e;
  }
  function clear(node) { while (node.firstChild) node.removeChild(node.firstChild); }
  function show(id, on) { $(id).hidden = !on; }

  // ------------------------------------------------------------------- API
  function ensureToken() {
    var saved = localStorage.getItem(TOKEN_KEY);
    if (saved) return Promise.resolve(saved);
    return fetch('/v1/installs', { method: 'POST', headers: { 'ngrok-skip-browser-warning': '1' } })
      .then(function (res) { return res.json(); })
      .then(function (body) {
        if (!body || !body.token) throw new Error('register');
        localStorage.setItem(TOKEN_KEY, body.token);
        return body.token;
      });
  }
  function request(path, init, retried) {
    init = init || {};
    return ensureToken().then(function (token) {
      init.headers = Object.assign({}, init.headers, { authorization: 'Bearer ' + token, 'ngrok-skip-browser-warning': '1' });
      return fetch(path, init);
    }).then(function (res) {
      if (res.status === 401 && !retried) {
        localStorage.removeItem(TOKEN_KEY);
        return request(path, init, true);
      }
      return res;
    });
  }
  function readError(res) {
    return res.json().catch(function () { return null; }).then(function (body) {
      var e = (body && body.error) || {};
      return { code: e.code || ('http_' + res.status), message: e.message || '', quota: e.quota };
    });
  }
  var MESSAGES = {
    unauthorized: 'Phiên đã hết hạn. Hãy thử lại.',
    invalid_image: 'Ảnh không dùng được. Hãy chọn ảnh JPEG hoặc PNG khác.',
    no_objects: 'Không thấy đồ vật rõ ràng trong ảnh. Hãy thử ảnh gần và rõ hơn.',
    service_busy: 'Dịch vụ đã hết lượt hôm nay. Hãy thử lại ngày mai.',
    rate_limited: 'Bạn thao tác hơi nhanh. Hãy thử lại sau ít giây.',
    in_progress: 'Yêu cầu này đang được xử lý. Hãy chờ giây lát.',
    invalid_content: 'AI trả về nội dung chưa hợp lệ. Hãy thử lại.',
    provider_error: 'Dịch vụ AI đang tạm thời không khả dụng. Hãy thử lại.',
    timeout: 'Tạo bài mất quá nhiều thời gian. Hãy thử lại.',
    network: 'Không kết nối được tới máy chủ. Kiểm tra mạng và đảm bảo server đang chạy.'
  };
  var FINAL = { invalid_image: 1, no_objects: 1, service_busy: 1, quota_exceeded: 1 };
  function describeError(err) {
    if (err.code === 'quota_exceeded') {
      var when = err.quota && err.quota.resetsAt ? new Date(err.quota.resetsAt) : null;
      return 'Bạn đã dùng hết lượt tạo bài hôm nay.' + (when ? ' Lượt mới có từ ' + when.toLocaleTimeString('vi-VN', { hour: '2-digit', minute: '2-digit' }) + '.' : '');
    }
    return MESSAGES[err.code] || ('Lỗi: ' + err.code + (err.message ? ' - ' + err.message : ''));
  }
  function setQuota(q) {
    if (!q) return;
    $('quota').textContent = 'Còn ' + q.remaining + '/' + q.limit + ' lượt tạo bài hôm nay.';
  }
  function refreshQuota() {
    request('/v1/quota').then(function (res) { return res.ok ? res.json() : null; }).then(setQuota).catch(function () {
      $('quota').textContent = '';
    });
  }

  // ----------------------------------------------------------- picking photos
  function prepare(file) {
    return createImageBitmap(file, { imageOrientation: 'from-image' })
      .catch(function () { return createImageBitmap(file); })
      .then(function (bmp) {
        var scale = Math.min(1, MAX_EDGE / Math.max(bmp.width, bmp.height));
        var w = Math.max(1, Math.round(bmp.width * scale)), h = Math.max(1, Math.round(bmp.height * scale));
        var canvas = document.createElement('canvas');
        canvas.width = w; canvas.height = h;
        canvas.getContext('2d').drawImage(bmp, 0, 0, w, h);
        return new Promise(function (resolve, reject) {
          canvas.toBlob(function (b) { b ? resolve(b) : reject(new Error('toBlob')); }, 'image/jpeg', 0.88);
        });
      });
  }
  function picked(file) {
    if (!file) return;
    prepare(file).then(function (blob) {
      state.blob = blob;
      state.requestId = randomId();
      if (state.previewUrl) URL.revokeObjectURL(state.previewUrl);
      state.previewUrl = URL.createObjectURL(blob);
      $('preview').src = state.previewUrl;
      $('go').hidden = false;
      $('go').textContent = 'Tạo bài học';
      show('previewBox', true);
      showStatus(null);
    }).catch(function () {
      showStatus({ error: 'Không đọc được ảnh này. Hãy chọn ảnh khác.' });
    });
  }
  $('cam').onchange = function (e) { picked(e.target.files[0]); e.target.value = ''; };
  $('lib').onchange = function (e) { picked(e.target.files[0]); e.target.value = ''; };

  // ------------------------------------------------------------------ status
  function showStatus(s) {
    var box = $('status');
    clear(box);
    if (state.timer) { clearInterval(state.timer); state.timer = null; }
    if (!s) { box.hidden = true; return; }
    box.hidden = false;
    if (s.error) {
      var card = el('div', s.error, 'card error');
      box.appendChild(card);
      return;
    }
    var card2 = el('div', undefined, 'card');
    var spin = el('span', undefined, 'spin');
    var label = el('span', 'Đang tạo bài học từ ảnh của bạn... 0 giây');
    card2.appendChild(spin); card2.appendChild(label);
    box.appendChild(card2);
    var started = Date.now();
    state.timer = setInterval(function () {
      label.textContent = 'Đang tạo bài học từ ảnh của bạn... ' + Math.round((Date.now() - started) / 1000) + ' giây';
    }, 500);
  }

  // ------------------------------------------------------------------ layout
  // Same rules as the app: every tag sits right next to its own dot (right,
  // then left, above, below, then the corners), moving further away only when
  // the nearest spots are taken. A spot may not cover a tag or any dot.
  function inflate(r, d) { return { l: r.l - d, t: r.t - d, w: r.w + 2 * d, h: r.h + 2 * d }; }
  function contains(r, p) { return p.x >= r.l && p.x <= r.l + r.w && p.y >= r.t && p.y <= r.t + r.h; }
  function overlapArea(a, b) {
    var iw = Math.min(a.l + a.w, b.l + b.w) - Math.max(a.l, b.l);
    var ih = Math.min(a.t + a.h, b.t + b.h) - Math.max(a.t, b.t);
    return iw > 0 && ih > 0 ? iw * ih : 0;
  }
  function anchorOf(o) {
    if (o.point) return { x: o.point.x, y: o.point.y };
    return { x: o.box.left + o.box.width / 2, y: o.box.top + o.box.height / 2 };
  }
  var measure = document.createElement('canvas').getContext('2d');
  function labelWidth(o) {
    measure.font = '700 14px system-ui, sans-serif';
    return measure.measureText(o.word).width + 26;
  }
  function candidates(a, w, gap, areaW, areaH) {
    var h = LABEL_H, d = DOT_R + gap;
    var spots = [
      { x: a.x + d, y: a.y - h / 2 },
      { x: a.x - d - w, y: a.y - h / 2 },
      { x: a.x - w / 2, y: a.y - d - h },
      { x: a.x - w / 2, y: a.y + d },
      { x: a.x + gap, y: a.y - d - h },
      { x: a.x - gap - w, y: a.y - d - h },
      { x: a.x + gap, y: a.y + d },
      { x: a.x - gap - w, y: a.y + d }
    ];
    function fit(v, len, total) { return Math.min(Math.max(v, EDGE), Math.max(EDGE, total - len - EDGE)); }
    return spots.map(function (s) { return { l: fit(s.x, w, areaW), t: fit(s.y, h, areaH), w: w, h: h }; });
  }
  function costOf(rect, index, anchors, placed) {
    var cost = 0;
    if (contains(inflate(rect, DOT_R), anchors[index])) cost += 100000;
    for (var k = 0; k < anchors.length; k++) {
      if (k === index) continue;
      if (contains(inflate(rect, DOT_R), anchors[k])) cost += 5000;
      if (placed[k]) {
        var area = overlapArea(inflate(rect, 2), placed[k]);
        if (area > 0) cost += 1000 + area;
      }
    }
    return cost;
  }
  function placeLabels(objects, w, h) {
    var anchors = objects.map(function (o) {
      var a = anchorOf(o);
      return { x: Math.min(Math.max(a.x, 0), 1) * w, y: Math.min(Math.max(a.y, 0), 1) * h };
    });
    var maxW = Math.max(60, w * 0.5);
    var widths = objects.map(function (o) { return Math.min(labelWidth(o), maxW); });
    var order = objects.map(function (_, i) { return i; }).sort(function (a, b) {
      return anchors[a].y - anchors[b].y || anchors[a].x - anchors[b].x;
    });
    var rects = new Array(objects.length);
    order.forEach(function (i) {
      var best = null, bestCost = Infinity, done = false;
      for (var g = 0; g < GAPS.length && !done; g++) {
        var cands = candidates(anchors[i], widths[i], GAPS[g], w, h);
        for (var c = 0; c < cands.length; c++) {
          var cost = costOf(cands[c], i, anchors, rects);
          if (cost === 0) { best = cands[c]; done = true; break; }
          if (cost < bestCost) { bestCost = cost; best = cands[c]; }
        }
      }
      rects[i] = best;
    });
    return objects.map(function (o, i) { return { object: o, rect: rects[i], anchor: anchors[i] }; });
  }

  // ---------------------------------------------------------------- generate
  $('go').onclick = function () {
    if (!state.blob) return;
    $('go').disabled = true;
    showStatus({});
    var started = Date.now();
    var form = new FormData();
    form.append('requestId', state.requestId);
    form.append('image', state.blob, 'photo.jpg');
    request('/v1/lessons', { method: 'POST', body: form }).then(function (res) {
      if (!res.ok) {
        return readError(res).then(function (err) {
          showStatus({ error: describeError(err) });
          setQuota(err.quota);
          if (FINAL[err.code]) state.requestId = null;
          $('go').textContent = FINAL[err.code] ? 'Tạo bài học' : 'Thử lại';
          if (FINAL[err.code]) { $('go').hidden = true; } else { $('go').hidden = false; }
          refreshQuota();
        });
      }
      return res.json().then(function (body) {
        showStatus(null);
        state.lesson = body.lesson;
        state.removed = {};
        state.stale = false;
        state.selected = body.lesson.objects.length ? body.lesson.objects[0].id : null;
        state.ms = Date.now() - started;
        state.models = (body.debug && body.debug.models) || [];
        setQuota(body.quota);
        $('raw').textContent = JSON.stringify(body, null, 2);
        openViewer();
      });
    }).catch(function () {
      showStatus({ error: MESSAGES.network });
    }).then(function () {
      $('go').disabled = false;
    });
  };

  // ------------------------------------------------------------------ speech
  function speak(text) {
    if (!('speechSynthesis' in window)) { alert('Trình duyệt này không hỗ trợ đọc to.'); return; }
    window.speechSynthesis.cancel();
    var u = new SpeechSynthesisUtterance(text);
    u.lang = 'en-US';
    var voices = window.speechSynthesis.getVoices().filter(function (v) { return /^en[-_]US/i.test(v.lang); });
    if (voices.length) u.voice = voices[0];
    u.rate = $('slow').checked ? 0.6 : 0.95;
    window.speechSynthesis.speak(u);
  }

  // ------------------------------------------------------------------ viewer
  function vp() { return { w: window.innerWidth, h: window.innerHeight }; }
  function peekHeight() { var v = vp(); return Math.round(Math.min(Math.max(360, v.h * 0.44), v.h * 0.6)); }
  function fullHeight() { return Math.round(vp().h * 0.88); }
  function retained() { return state.lesson.objects.filter(function (o) { return !state.removed[o.id]; }); }
  function indexOfSelected() {
    var ids = retained().map(function (o) { return o.id; });
    return Math.max(0, ids.indexOf(state.selected));
  }

  // The photo fills the screen (as large as fits) and sits under the sheet. If
  // the sheet would cover the chosen dot, the photo moves up until it does not.
  function fitStage(sheetH) {
    if (!state.lesson || !state.imgW) return;
    var v = vp();
    var s = Math.min(v.w / state.imgW, (v.h - TOP_SAFE) / state.imgH);
    var w = Math.round(state.imgW * s), h = Math.round(state.imgH * s);
    var sheetTop = v.h - sheetH;
    var area = sheetTop - TOP_SAFE;
    var top = h <= area ? TOP_SAFE + Math.round((area - h) / 2) : TOP_SAFE;
    var reading = sheetH >= (peekHeight() + fullHeight()) / 2 - 1;
    $('viewer').classList.toggle('reading', reading);
    var sel = state.lesson.objects.filter(function (o) { return o.id === state.selected; })[0];
    if (sel && !reading) {
      var a = anchorOf(sel);
      var y = top + a.y * h, limit = sheetTop - 96;
      if (y > limit) top -= Math.round(y - limit);
    }
    top = Math.max(top, -(h - 140));
    var left = Math.round((v.w - w) / 2);
    var resized = !state.fit || state.fit.w !== w || state.fit.h !== h;
    state.fit = { w: w, h: h, left: left, top: top };
    var st = $('stage');
    st.style.width = w + 'px'; st.style.height = h + 'px';
    st.style.left = left + 'px'; st.style.top = top + 'px';
    if (resized) drawStage();
  }

  function applySheet() {
    var h = state.sheet === 'full' ? fullHeight() : peekHeight();
    $('sheet').style.height = h + 'px';
    fitStage(h);
  }

  // Tag modes: 0 every tag, 1 only the chosen one (the others stay dots), 2 clean photo.
  var TAG_LABELS = ['Nhãn: tất cả', 'Nhãn: đang chọn', 'Nhãn: ẩn'];
  function drawStage() {
    var lesson = state.lesson;
    if (!lesson || !state.fit) return;
    var stage = $('stage');
    var w = state.fit.w, h = state.fit.h;
    Array.prototype.slice.call(stage.querySelectorAll('.tag, .dot')).forEach(function (n) { stage.removeChild(n); });
    var svg = $('lines');
    svg.setAttribute('width', w); svg.setAttribute('height', h);
    clear(svg);
    if (state.tagMode === 2) return;
    var objects = retained();
    var placed = placeLabels(objects, w, h);
    var ordered = placed.filter(function (p) { return p.object.id !== state.selected; })
      .concat(placed.filter(function (p) { return p.object.id === state.selected; }));
    var NS = 'http://www.w3.org/2000/svg';
    ordered.forEach(function (p) {
      var active = p.object.id === state.selected;
      var showTag = state.tagMode === 0 || active;
      var color = active ? '#b65b32' : '#244a3c';
      var r = p.rect;
      var tx = Math.min(Math.max(p.anchor.x, r.l), r.l + r.w), ty = Math.min(Math.max(p.anchor.y, r.t), r.t + r.h);
      if (showTag && Math.hypot(p.anchor.x - tx, p.anchor.y - ty) > 1) {
        [['#fff', active ? 5.5 : 4.5], [color, active ? 3 : 2.4]].forEach(function (spec) {
          var line = document.createElementNS(NS, 'line');
          line.setAttribute('x1', tx); line.setAttribute('y1', ty);
          line.setAttribute('x2', p.anchor.x); line.setAttribute('y2', p.anchor.y);
          line.setAttribute('stroke', spec[0]); line.setAttribute('stroke-width', spec[1]); line.setAttribute('stroke-linecap', 'round');
          svg.appendChild(line);
        });
      }
      [['#fff', active ? DOT_R + 1.5 : DOT_R], [color, active ? 6.5 : 5]].forEach(function (spec) {
        var c = document.createElementNS(NS, 'circle');
        c.setAttribute('cx', p.anchor.x); c.setAttribute('cy', p.anchor.y); c.setAttribute('r', spec[1]); c.setAttribute('fill', spec[0]);
        svg.appendChild(c);
      });
      var dot = el('button', undefined, 'dot');
      dot.style.left = p.anchor.x + 'px'; dot.style.top = p.anchor.y + 'px';
      dot.setAttribute('aria-label', p.object.word + ', ' + p.object.wordMeaning);
      dot.onclick = function () { select(p.object.id); };
      stage.appendChild(dot);
      if (showTag) {
        var tag = el('button', p.object.word, 'tag' + (active ? ' active' : ''));
        tag.style.left = r.l + 'px'; tag.style.top = r.t + 'px'; tag.style.width = r.w + 'px';
        tag.setAttribute('aria-label', p.object.word + ', ' + p.object.wordMeaning);
        tag.onclick = function () { select(p.object.id); };
        stage.appendChild(tag);
      }
    });
  }

  // The first object is open from the start; choosing from the photo, the
  // pager or the paragraph all end up here.
  function select(id, fromPager) {
    state.selected = id;
    if (state.tab !== 'phrases') setTab('phrases');
    if (!fromPager) syncPager(true);
    updateCount();
    fitStage(parseFloat($('sheet').style.height) || peekHeight());
    drawStage();
  }

  function setTab(tab) {
    state.tab = tab;
    $('tabPhrases').classList.toggle('on', tab === 'phrases');
    $('tabPara').classList.toggle('on', tab === 'para');
    $('phrasesView').hidden = tab !== 'phrases';
    $('paraView').hidden = tab !== 'para';
    // Reading the paragraph needs room; looking at an object needs the photo.
    state.sheet = tab === 'para' ? 'full' : 'peek';
    applySheet();
    if (tab === 'phrases') syncPager(false);
  }
  $('tabPhrases').onclick = function () { setTab('phrases'); };
  $('tabPara').onclick = function () { setTab('para'); };

  // ---- the pager: one page per object, swipe sideways
  function buildPage(o, idx, total) {
    var page = el('section', undefined, 'page');
    var head = el('div', undefined, 'word');
    head.appendChild(el('b', o.word));
    head.appendChild(el('span', o.wordIpa, 'ipa'));
    var say = el('button', 'Nghe từ', 'small alt');
    say.onclick = function () { speak(o.word); };
    head.appendChild(say);
    head.appendChild(el('span', (idx + 1) + ' / ' + total, 'cnt'));
    page.appendChild(head);
    page.appendChild(el('div', o.wordMeaning, 'muted'));
    o.phrases.forEach(function (p) {
      var card = el('div', undefined, 'pcard');
      var t = el('div', undefined, 't');
      t.appendChild(el('div', p.english, 'en'));
      t.appendChild(el('div', p.meaning, 'vi'));
      var ipaLine = el('div', p.ipa, 'ipa');
      if (p.focus) {
        ipaLine.appendChild(document.createTextNode('  '));
        ipaLine.appendChild(el('span', '\u00B7 có trong đoạn văn', 'flag'));
      }
      t.appendChild(ipaLine);
      card.appendChild(t);
      card.appendChild(el('div', '▶', 'play'));
      card.onclick = function () { speak(p.english); };
      page.appendChild(card);
    });
    var rm = el('button', 'Bỏ đồ vật này (nhận diện sai)', 'small alt');
    rm.onclick = function () { removeObject(o.id); };
    page.appendChild(rm);
    return page;
  }
  function buildPages() {
    var pages = $('pages');
    clear(pages);
    var list = retained();
    list.forEach(function (o, i) { pages.appendChild(buildPage(o, i, list.length)); });
  }
  function updateCount() {
    var n = state.lesson ? retained().length : 0;
    $('count').textContent = n ? (indexOfSelected() + 1) + ' / ' + n : 'Không còn đồ vật';
  }
  function syncPager(smooth) {
    var pages = $('pages'), w = pages.clientWidth;
    if (!w) return;
    state.lock = true;
    pages.scrollTo({ left: indexOfSelected() * w, behavior: smooth ? 'smooth' : 'auto' });
    clearTimeout(state.lockTimer);
    state.lockTimer = setTimeout(function () { state.lock = false; }, smooth ? 450 : 80);
    updateCount();
  }
  $('pages').addEventListener('scroll', function () {
    if (state.lock) return;
    clearTimeout(state.scrollTimer);
    state.scrollTimer = setTimeout(function () {
      var pages = $('pages'), w = pages.clientWidth;
      if (!w || !state.lesson) return;
      var list = retained(), i = Math.round(pages.scrollLeft / w);
      if (list[i] && list[i].id !== state.selected) select(list[i].id, true);
    }, 90);
  });
  function step(delta) {
    var list = retained(), i = indexOfSelected() + delta;
    if (list[i]) select(list[i].id);
  }
  $('prev').onclick = function () { step(-1); };
  $('next').onclick = function () { step(1); };

  // ---- the sheet: drag the handle, or tap it to switch between small and large
  var drag = null;
  $('grab').addEventListener('pointerdown', function (e) {
    drag = { y0: e.clientY, h0: $('sheet').offsetHeight, moved: false };
    $('grab').setPointerCapture(e.pointerId);
    $('viewer').classList.add('dragging');
  });
  $('grab').addEventListener('pointermove', function (e) {
    if (!drag) return;
    var dy = drag.y0 - e.clientY;
    if (Math.abs(dy) > 4) drag.moved = true;
    var h = Math.min(Math.max(drag.h0 + dy, peekHeight()), fullHeight());
    $('sheet').style.height = h + 'px';
    fitStage(h);
  });
  function endDrag() {
    if (!drag) return;
    var now = $('sheet').offsetHeight, mid = (peekHeight() + fullHeight()) / 2;
    var moved = drag.moved;
    drag = null;
    $('viewer').classList.remove('dragging');
    var next = moved ? (now > mid ? 'full' : 'peek') : (state.sheet === 'full' ? 'peek' : 'full');
    state.sheet = next;
    if (next === 'full' && state.tab === 'phrases' && !moved) { /* a tap on the handle only resizes */ }
    applySheet();
  }
  $('grab').addEventListener('pointerup', endDrag);
  $('grab').addEventListener('pointercancel', endDrag);

  // ---- the paragraph tab
  function highlight(parent, text, infos) {
    var lower = text.toLowerCase(), i = 0;
    while (i < text.length) {
      var best = -1, hit = null;
      infos.forEach(function (info) {
        var k = lower.indexOf(info.text.toLowerCase(), i);
        if (k >= 0 && (best < 0 || k < best)) { best = k; hit = info; }
      });
      if (best < 0) { parent.appendChild(document.createTextNode(text.slice(i))); return; }
      if (best > i) parent.appendChild(document.createTextNode(text.slice(i, best)));
      var strong = el('strong', text.slice(best, best + hit.text.length), 'focus');
      strong.onclick = (function (id) { return function () { select(id); }; })(hit.id);
      parent.appendChild(strong);
      i = best + hit.text.length;
    }
  }
  function renderParagraph() {
    var p = $('paragraph'), tr = $('translation');
    clear(p); clear(tr);
    var infos = [];
    retained().forEach(function (o) {
      o.phrases.forEach(function (ph) { if (ph.focus) infos.push({ text: ph.english, id: o.id }); });
    });
    var sentences = state.lesson.paragraph.sentences;
    var line = el('p');
    line.style.margin = '0';
    sentences.forEach(function (s, i) {
      if (i) line.appendChild(document.createTextNode(' '));
      highlight(line, s.english, infos);
    });
    p.appendChild(line);
    sentences.forEach(function (s) {
      var d = el('div');
      d.style.margin = '8px 0';
      d.appendChild(el('div', s.vietnamese));
      d.appendChild(el('div', s.ipa, 'ipa'));
      tr.appendChild(d);
    });
    $('stale').hidden = !state.stale;
    $('readAll').onclick = function () { speak(sentences.map(function (s) { return s.english; }).join(' ')); };
  }

  function removeObject(id) {
    state.removed[id] = true;
    state.stale = true;
    var list = retained();
    state.selected = list.length ? list[0].id : null;
    buildPages();
    renderParagraph();
    if (!list.length) { drawStage(); updateCount(); return; }
    select(state.selected);
  }
  $('regen').onclick = function () {
    var btn = $('regen');
    var objects = retained().map(function (o) {
      var f = o.phrases.filter(function (p) { return p.focus; })[0];
      return { word: o.word, focusPhrase: f ? f.english : o.phrases[0].english };
    });
    if (!objects.length) { alert('Hãy giữ lại ít nhất một đồ vật.'); return; }
    btn.disabled = true;
    request('/v1/lessons/paragraph', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ requestId: randomId(), objects: objects })
    }).then(function (res) {
      if (!res.ok) return readError(res).then(function (err) { alert(describeError(err)); });
      return res.json().then(function (body) {
        state.lesson.paragraph = body.paragraph;
        state.stale = false;
        setQuota(body.quota);
        renderParagraph();
      });
    }).catch(function () { alert(MESSAGES.network); }).then(function () { btn.disabled = false; });
  };

  // ---- opening and closing
  $('eye').onclick = function () {
    state.tagMode = (state.tagMode + 1) % 3;
    $('eye').textContent = TAG_LABELS[state.tagMode];
    drawStage();
  };
  function layoutAll() {
    applySheet();
    drawStage();
    syncPager(false);
  }
  function openViewer() {
    show('home', false);
    $('viewer').hidden = false;
    state.tab = 'phrases'; state.sheet = 'peek'; state.fit = null;
    state.tagMode = retained().length > 5 ? 1 : 0;
    $('eye').textContent = TAG_LABELS[state.tagMode];
    $('tabPhrases').classList.add('on'); $('tabPara').classList.remove('on');
    $('phrasesView').hidden = false; $('paraView').hidden = true;
    var seconds = state.ms ? (state.ms / 1000).toFixed(1) + ' giây' : '';
    var used = state.models && state.models.length ? ' · ' + state.models.join(' → ') : '';
    $('info').textContent = seconds + used;
    buildPages();
    renderParagraph();
    var img = $('photo');
    img.onload = function () {
      state.imgW = img.naturalWidth; state.imgH = img.naturalHeight;
      layoutAll();
    };
    img.src = state.previewUrl;
    if (img.complete && img.naturalWidth) img.onload();
  }
  function closeViewer() {
    $('viewer').hidden = true;
    show('home', true);
    show('previewBox', false);
    $('go').hidden = false; $('go').textContent = 'Tạo bài học';
    window.scrollTo(0, 0);
  }
  $('back').onclick = closeViewer;
  window.addEventListener('resize', function () { if (!$('viewer').hidden && state.lesson) layoutAll(); });

  refreshQuota();
})();
</script>
</body>
</html>
`;

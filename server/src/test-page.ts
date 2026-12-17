// A single self-contained page for trying the lesson flow in any browser,
// including Safari on an iPhone through the tunnel. It is a test client for the
// HTTP API, not the app: it has no storage beyond a token in localStorage.
//
// Written without backticks or template placeholders so it can live in a raw
// template string. All text from the server (words, phrases, sentences) is put
// on the page with textContent, never as HTML.
export const TEST_PAGE_HTML = String.raw`<!doctype html>
<html lang="vi">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Easy Languages - trang test</title>
<style>
  :root { --ink:#203d32; --muted:#66726b; --green:#284e40; --orange:#b65b32; --bg:#f6f3ea; --card:#fff; --line:#e2ddcf; }
  * { box-sizing: border-box; }
  body { margin:0; background:var(--bg); color:var(--ink); font:16px/1.5 system-ui,-apple-system,Segoe UI,Roboto,sans-serif; }
  main { max-width:720px; margin:0 auto; padding:16px 16px 64px; }
  h1 { font-size:22px; margin:8px 0 4px; }
  h1 small { font-weight:400; color:var(--muted); font-size:14px; }
  h2 { font-size:17px; margin:20px 0 8px; }
  .muted { color:var(--muted); font-size:13px; }
  .row { display:flex; gap:10px; flex-wrap:wrap; margin:12px 0; }
  button, .btn { appearance:none; border:0; border-radius:999px; background:var(--green); color:#fff; font:inherit; font-weight:600; padding:10px 18px; cursor:pointer; text-align:center; }
  .btn.alt, button.alt { background:#fff; color:var(--green); border:1.5px solid var(--green); }
  button.small { padding:4px 12px; font-size:13px; }
  button:disabled { opacity:.5; cursor:default; }
  .card { background:var(--card); border:1px solid var(--line); border-radius:16px; padding:14px 16px; margin:12px 0; }
  .error { background:#fdecea; border-color:#f3b8b0; color:#7a2318; }
  .notice { background:#eef5f0; }
  .stage { position:relative; width:100%; border-radius:16px; overflow:hidden; background:#ddd; }
  .stage img { display:block; width:100%; height:auto; }
  .stage svg { position:absolute; inset:0; pointer-events:none; }
  .tag { position:absolute; height:28px; line-height:25px; padding:0 8px; border:2px solid #fff; border-radius:14px; background:var(--green); color:#fff; font-size:13px; font-weight:600; white-space:nowrap; overflow:hidden; text-overflow:ellipsis; box-shadow:0 0 4px rgba(0,0,0,.35); }
  .tag.active { background:var(--orange); }
  .dot { position:absolute; width:40px; height:40px; margin:-20px 0 0 -20px; background:transparent; padding:0; border-radius:50%; }
  .phrase { display:flex; align-items:center; gap:8px; padding:6px 0; border-top:1px solid var(--line); }
  .phrase:first-of-type { border-top:0; }
  .phrase .t { flex:1; }
  .ipa { color:var(--muted); font-size:14px; }
  mark, strong.focus { background:#fff1c2; font-weight:700; padding:0 2px; border-radius:3px; }
  details { margin-top:8px; }
  pre { white-space:pre-wrap; word-break:break-word; font-size:12px; background:#f0ece0; padding:10px; border-radius:10px; max-height:300px; overflow:auto; }
  .spin { display:inline-block; width:14px; height:14px; border:2px solid var(--line); border-top-color:var(--green); border-radius:50%; animation:s 0.8s linear infinite; vertical-align:-2px; margin-right:8px; }
  @keyframes s { to { transform:rotate(360deg); } }
  [hidden] { display:none !important; }
</style>
</head>
<body>
<main>
  <h1>Easy Languages <small>trang test</small></h1>
  <p class="muted" id="quota">Đang kiểm tra lượt tạo bài...</p>

  <section id="pick">
    <div class="row">
      <label class="btn">Chụp ảnh<input id="cam" type="file" accept="image/*" capture="environment" hidden></label>
      <label class="btn alt">Chọn ảnh có sẵn<input id="lib" type="file" accept="image/*" hidden></label>
    </div>
    <div id="previewBox" hidden>
      <div class="stage"><img id="preview" alt="Ảnh đã chọn"></div>
      <p class="muted notice card">Ảnh này sẽ được gửi tới dịch vụ AI để nhận diện đồ vật khi bạn nhấn "Tạo bài học". Vị trí GPS trong ảnh bị xóa trước khi gửi. Không nhận diện danh tính người trong ảnh.</p>
      <div class="row"><button id="go">Tạo bài học</button></div>
    </div>
  </section>

  <section id="status" hidden></section>

  <section id="result" hidden>
    <div id="info" class="muted"></div>
    <div class="stage" id="stage"><img id="photo" alt="Ảnh bài học"><svg id="lines"></svg></div>
    <div class="card" id="object"></div>
    <div class="card" id="paragraphCard">
      <div class="row" style="margin:0 0 8px">
        <button class="small" id="readAll">Nghe đoạn văn</button>
        <label class="muted"><input type="checkbox" id="slow"> Đọc chậm</label>
      </div>
      <div id="stale" class="muted" hidden>Đoạn văn cần cập nhật vì đã bỏ đồ vật.
        <button class="small" id="regen">Tạo lại đoạn văn</button></div>
      <div id="paragraph"></div>
      <details><summary class="muted">Bản dịch và IPA</summary><div id="translation"></div></details>
    </div>
    <details><summary class="muted">Dữ liệu JSON thô</summary><pre id="raw"></pre></details>
    <div class="row"><button class="alt" id="again">Chụp ảnh khác</button></div>
  </section>
</main>
<script>
(function () {
  'use strict';
  var TOKEN_KEY = 'easylang_token';
  var MAX_EDGE = 1600;
  var LABEL_H = 28, MARGIN = 8, GAP = 6, CLEAR = LABEL_H + 2 * MARGIN;
  var $ = function (id) { return document.getElementById(id); };
  var state = { blob: null, previewUrl: null, requestId: null, lesson: null, selected: null, removed: {}, stale: false, timer: null };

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
      show('result', false);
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
        renderResult();
      });
    }).catch(function () {
      showStatus({ error: MESSAGES.network });
    }).then(function () {
      $('go').disabled = false;
    });
  };
  $('again').onclick = function () {
    show('result', false); show('previewBox', false); $('go').hidden = false; $('go').textContent = 'Tạo bài học';
    window.scrollTo(0, 0);
  };

  // ------------------------------------------------------------------ layout
  // Same placement rules as the app: labels sit on a rail along the nearest
  // photo edge, never overlap, and a dot too close to a rail uses the other.
  function layoutRail(centers, widths, total) {
    var n = centers.length;
    var order = centers.map(function (_, i) { return i; }).sort(function (a, b) { return centers[a] - centers[b]; });
    var lefts = new Array(n);
    order.forEach(function (i) {
      lefts[i] = Math.min(Math.max(centers[i] - widths[i] / 2, 0), Math.max(0, total - widths[i]));
    });
    for (var k = 1; k < n; k++) {
      var min = lefts[order[k - 1]] + widths[order[k - 1]] + GAP;
      if (lefts[order[k]] < min) lefts[order[k]] = min;
    }
    for (var j = n - 1; j >= 0; j--) {
      var limit = j === n - 1 ? total : lefts[order[j + 1]] - GAP;
      var max = limit - widths[order[j]];
      if (lefts[order[j]] > max) lefts[order[j]] = max;
    }
    return lefts.map(function (l) { return Math.max(l, 0); });
  }
  function anchorOf(o) {
    if (o.point) return { x: o.point.x, y: o.point.y };
    return { x: o.box.left + o.box.width / 2, y: o.box.top + o.box.height / 2 };
  }
  var measure = document.createElement('canvas').getContext('2d');
  function labelWidth(o) {
    measure.font = '600 13px system-ui, sans-serif';
    return measure.measureText(o.word).width + 22;
  }
  function placeLabels(objects, w, h) {
    var anchors = objects.map(function (o) {
      var a = anchorOf(o);
      return { x: Math.min(Math.max(a.x, 0), 1) * w, y: Math.min(Math.max(a.y, 0), 1) * h };
    });
    var rails = { top: [], bottom: [] };
    objects.forEach(function (o, i) {
      var top = anchors[i].y < h / 2;
      if (top && anchors[i].y < CLEAR) top = false;
      else if (!top && anchors[i].y > h - CLEAR) top = true;
      rails[top ? 'top' : 'bottom'].push(i);
    });
    // With many objects one rail can run out of room (all dots in one half):
    // move the labels whose dots are closest to the other edge across, as long
    // as that rail would not sit on top of their dot.
    function load(idx) {
      return idx.reduce(function (sum, i) { return sum + labelWidth(objects[i]); }, 0) + GAP * Math.max(0, idx.length - 1);
    }
    function balance(from, to, fromTop) {
      while (from.length > 1 && load(from) > w) {
        var pick = -1;
        from.forEach(function (i) {
          var dy = anchors[i].y;
          var allowed = fromTop ? dy <= h - CLEAR : dy >= CLEAR;
          if (!allowed) return;
          if (pick < 0 || (fromTop ? dy > anchors[pick].y : dy < anchors[pick].y)) pick = i;
        });
        if (pick < 0) break;
        from.splice(from.indexOf(pick), 1);
        to.push(pick);
      }
    }
    balance(rails.top, rails.bottom, true);
    balance(rails.bottom, rails.top, false);
    var placed = new Array(objects.length);
    ['top', 'bottom'].forEach(function (name) {
      var idx = rails[name];
      if (!idx.length) return;
      var room = (w - GAP * (idx.length - 1)) / idx.length;
      var widths = idx.map(function (i) { return Math.min(labelWidth(objects[i]), Math.max(room, 0)); });
      var lefts = layoutRail(idx.map(function (i) { return anchors[i].x; }), widths, w);
      var top = name === 'top' ? MARGIN : h - MARGIN - LABEL_H;
      idx.forEach(function (i, k) {
        placed[i] = { object: objects[i], left: lefts[k], top: top, width: widths[k], anchor: anchors[i], onTop: name === 'top' };
      });
    });
    return placed;
  }

  function drawStage() {
    var lesson = state.lesson;
    if (!lesson) return;
    var stage = $('stage'), img = $('photo');
    var w = stage.clientWidth, h = img.clientHeight;
    if (!w || !h) return;
    Array.prototype.slice.call(stage.querySelectorAll('.tag, .dot')).forEach(function (n) { stage.removeChild(n); });
    var svg = $('lines');
    svg.setAttribute('width', w); svg.setAttribute('height', h);
    clear(svg);
    var objects = lesson.objects.filter(function (o) { return !state.removed[o.id]; });
    var placed = placeLabels(objects, w, h);
    var ordered = placed.filter(function (p) { return p.object.id !== state.selected; })
      .concat(placed.filter(function (p) { return p.object.id === state.selected; }));
    var NS = 'http://www.w3.org/2000/svg';
    ordered.forEach(function (p) {
      var active = p.object.id === state.selected;
      var color = active ? '#b65b32' : '#284e40';
      var x1 = p.left + p.width / 2, y1 = p.onTop ? p.top + LABEL_H : p.top;
      [['#fff', active ? 5 : 4], [color, active ? 2.5 : 2]].forEach(function (spec) {
        var line = document.createElementNS(NS, 'line');
        line.setAttribute('x1', x1); line.setAttribute('y1', y1);
        line.setAttribute('x2', p.anchor.x); line.setAttribute('y2', p.anchor.y);
        line.setAttribute('stroke', spec[0]); line.setAttribute('stroke-width', spec[1]); line.setAttribute('stroke-linecap', 'round');
        svg.appendChild(line);
      });
      [['#fff', active ? 9 : 7.5], [color, active ? 6 : 5]].forEach(function (spec) {
        var c = document.createElementNS(NS, 'circle');
        c.setAttribute('cx', p.anchor.x); c.setAttribute('cy', p.anchor.y); c.setAttribute('r', spec[1]); c.setAttribute('fill', spec[0]);
        svg.appendChild(c);
      });
      var dot = el('button', undefined, 'dot');
      dot.style.left = p.anchor.x + 'px'; dot.style.top = p.anchor.y + 'px';
      dot.setAttribute('aria-label', p.object.word + ', ' + p.object.wordMeaning);
      dot.onclick = function () { select(p.object.id); };
      stage.appendChild(dot);
      var tag = el('button', p.object.word, 'tag' + (active ? ' active' : ''));
      tag.style.left = p.left + 'px'; tag.style.top = p.top + 'px'; tag.style.width = p.width + 'px';
      tag.setAttribute('aria-label', p.object.word + ', ' + p.object.wordMeaning);
      tag.onclick = function () { select(p.object.id); };
      stage.appendChild(tag);
    });
  }
  window.addEventListener('resize', drawStage);
  $('photo').onload = drawStage;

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

  // ------------------------------------------------------------------ result
  function select(id) { state.selected = id; drawStage(); renderObject(); }
  function retained() { return state.lesson.objects.filter(function (o) { return !state.removed[o.id]; }); }
  function focusPhrases() {
    var out = [];
    retained().forEach(function (o) {
      o.phrases.forEach(function (p) { if (p.focus) out.push(p.english); });
    });
    return out;
  }
  function renderObject() {
    var box = $('object');
    clear(box);
    var o = state.lesson.objects.filter(function (x) { return x.id === state.selected; })[0];
    if (!o) { box.hidden = true; return; }
    box.hidden = false;
    var head = el('div');
    head.appendChild(el('strong', o.word));
    head.appendChild(document.createTextNode(' '));
    head.appendChild(el('span', o.wordIpa, 'ipa'));
    var say = el('button', 'Nghe', 'small');
    say.style.marginLeft = '8px';
    say.onclick = function () { speak(o.word); };
    head.appendChild(say);
    box.appendChild(head);
    box.appendChild(el('div', o.wordMeaning, 'muted'));
    o.phrases.forEach(function (p) {
      var row = el('div', undefined, 'phrase');
      var t = el('div', undefined, 't');
      t.appendChild(el('div', (p.focus ? '★ ' : '') + p.english));
      t.appendChild(el('div', p.meaning + '  ', 'muted')).appendChild(el('span', p.ipa, 'ipa'));
      row.appendChild(t);
      var b = el('button', 'Nghe', 'small');
      b.onclick = function () { speak(p.english); };
      row.appendChild(b);
      box.appendChild(row);
    });
    var wrap = el('label', undefined, 'muted');
    var cb = document.createElement('input');
    cb.type = 'checkbox'; cb.checked = !!state.removed[o.id];
    cb.onchange = function () {
      if (cb.checked) state.removed[o.id] = true; else delete state.removed[o.id];
      state.stale = Object.keys(state.removed).length > 0;
      if (cb.checked) {
        var left = retained();
        state.selected = left.length ? left[0].id : null;
      }
      renderResult(true);
    };
    wrap.appendChild(cb);
    wrap.appendChild(document.createTextNode(' Bỏ đồ vật này (nhận diện sai)'));
    box.appendChild(wrap);
  }
  function highlight(parent, text, phrases) {
    var lower = text.toLowerCase(), i = 0;
    while (i < text.length) {
      var best = -1, len = 0;
      phrases.forEach(function (p) {
        var k = lower.indexOf(p.toLowerCase(), i);
        if (k >= 0 && (best < 0 || k < best)) { best = k; len = p.length; }
      });
      if (best < 0) { parent.appendChild(document.createTextNode(text.slice(i))); return; }
      if (best > i) parent.appendChild(document.createTextNode(text.slice(i, best)));
      parent.appendChild(el('strong', text.slice(best, best + len), 'focus'));
      i = best + len;
    }
  }
  function renderParagraph() {
    var p = $('paragraph'), tr = $('translation');
    clear(p); clear(tr);
    var phrases = focusPhrases();
    var sentences = state.lesson.paragraph.sentences;
    var line = el('p');
    sentences.forEach(function (s, i) {
      if (i) line.appendChild(document.createTextNode(' '));
      highlight(line, s.english, phrases);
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
  function renderResult(keepPhoto) {
    show('result', true);
    show('previewBox', false);
    var lesson = state.lesson;
    if (!keepPhoto) {
      $('photo').src = state.previewUrl;
      var seconds = state.ms ? (state.ms / 1000).toFixed(1) + ' giây' : '';
      var used = state.models && state.models.length ? ' · model: ' + state.models.join(' → ') : '';
      $('info').textContent = lesson.objects.length + ' đồ vật' + (seconds ? ' · ' + seconds : '') + used;
    }
    drawStage();
    renderObject();
    renderParagraph();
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

  refreshQuota();
})();
</script>
</body>
</html>
`;

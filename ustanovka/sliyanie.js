// Слияние JSON-настроек для установщика Автостарта на Mac. Запуск встроенным в macOS JavaScript: osascript -l JavaScript
// osascript -l JavaScript sliyanie.js slit <целевой.json> <заготовка.json> <выход.json> [МЕТКА=значение ...]
//   чужие ключи сохраняются, свои добавляются, списки дополняются без повторов, чужие значения не перезаписываются
// osascript -l JavaScript sliyanie.js proverit <файл.json>
// Ответ в stdout: ok, NE_JSON (целевой файл не читается как JSON, его не трогаем), NE_OBEKT
ObjC.import('Foundation');

function chitat(put) {
  var s = $.NSString.stringWithContentsOfFileEncodingError($(put), $.NSUTF8StringEncoding, null);
  if (!s || (s.isNil && s.isNil())) return null;
  return ObjC.unwrap(s);
}

function pisat(put, tekst) {
  return $(tekst).writeToFileAtomicallyEncodingError($(put), true, $.NSUTF8StringEncoding, null);
}

function obekt(x) { return x !== null && typeof x === 'object' && !Array.isArray(x); }

function slit(a, b) {
  if (Array.isArray(a) && Array.isArray(b)) {
    var out = a.slice();
    b.forEach(function (x) {
      var s = JSON.stringify(x);
      if (!out.some(function (y) { return JSON.stringify(y) === s; })) out.push(x);
    });
    return out;
  }
  if (obekt(a) && obekt(b)) {
    Object.keys(b).forEach(function (k) {
      a[k] = Object.prototype.hasOwnProperty.call(a, k) ? slit(a[k], b[k]) : b[k];
    });
    return a;
  }
  return a;
}

function run(argv) {
  var rezhim = argv[0];
  if (rezhim === 'proverit') {
    var t = chitat(argv[1]);
    if (t === null) return 'NET_FAILA';
    try { JSON.parse(t); return 'ok'; } catch (e) { return 'NE_JSON'; }
  }
  if (rezhim !== 'slit') return 'NEVERNYY_VYZOV';
  var shablon = chitat(argv[2]);
  for (var i = 4; i < argv.length; i++) {
    var j = argv[i].indexOf('=');
    var klyuch = argv[i].slice(0, j);
    var znachenie = argv[i].slice(j + 1);
    shablon = shablon.split(klyuch).join(JSON.stringify(znachenie).slice(1, -1));
  }
  var patch = JSON.parse(shablon);
  var tekst = chitat(argv[1]);
  var cel = {};
  if (tekst !== null && tekst.replace(/\s/g, '') !== '') {
    try { cel = JSON.parse(tekst); } catch (e) { return 'NE_JSON'; }
  }
  if (!obekt(cel)) return 'NE_OBEKT';
  pisat(argv[3], JSON.stringify(slit(cel, patch), null, 2) + '\n');
  return 'ok';
}

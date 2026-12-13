/* Tayfa pp (hazır avatar) üreteci — deterministik SVG avatarlar. Fotoğraf yükleme yok.
   Aynı tohum (takma ad) her zaman aynı yüzü verir. Hiçbir veri dışarı çıkmaz,
   harici istek yoktur. Uygulamadaki hazır avatar galerisi de aynı mantıkla çalışır. */
(function () {
  const BG = [
    ["#6c63ff", "#a855f7"], ["#3aa7ff", "#2ed9a5"], ["#ff6b9d", "#ff9f43"],
    ["#2ed9a5", "#3aa7ff"], ["#ffc542", "#ff8d7e"], ["#a855f7", "#3aa7ff"],
    ["#ff8d7e", "#ffc542"], ["#5c6580", "#8a6bff"]
  ];
  const SKIN = ["#ffd9b8", "#f6c39a", "#e8a875", "#c9885a", "#8d5a3b"];
  const HAIR = ["#2b2b33", "#5a3a1e", "#8a5a2b", "#d9a441", "#ece7df", "#c94f6d"];
  const SHIRT = ["#6c63ff", "#3aa7ff", "#2ed9a5", "#ff6b9d", "#ffc542", "#8a6bff"];
  const ACCENT = ["#ff5d5d", "#3aa7ff", "#2ed9a5", "#ffc542", "#a855f7", "#2b2b33"];

  const BASE_CAP =
    '<path d="M28 56 A32 35 0 0 1 92 56 Q92 32 60 28 Q28 32 28 56 Z" fill="HAIR"/>';

  function hash(str) {
    let h = 2166136261;
    for (let i = 0; i < str.length; i++) {
      h ^= str.charCodeAt(i);
      h = Math.imul(h, 16777619);
    }
    let st = h >>> 0;
    return function () {
      st = (Math.imul(st, 1664525) + 1013904223) >>> 0;
      return st / 4294967296;
    };
  }

  function frontHair(style, hair, accent) {
    const cap = BASE_CAP.split("HAIR").join(hair);
    switch (style) {
      case 0: // kısa
        return cap;
      case 1: // uzun
        return cap +
          '<rect x="22" y="46" width="13" height="50" rx="6.5" fill="' + hair + '"/>' +
          '<rect x="85" y="46" width="13" height="50" rx="6.5" fill="' + hair + '"/>';
      case 2: // kıvırcık
        return cap +
          '<circle cx="34" cy="36" r="12" fill="' + hair + '"/>' +
          '<circle cx="47" cy="26" r="13" fill="' + hair + '"/>' +
          '<circle cx="60" cy="22" r="13" fill="' + hair + '"/>' +
          '<circle cx="73" cy="26" r="13" fill="' + hair + '"/>' +
          '<circle cx="86" cy="36" r="12" fill="' + hair + '"/>';
      case 3: // topuz
        return cap + '<circle cx="60" cy="15" r="12" fill="' + hair + '"/>';
      case 4: // şapka
        return '<path d="M26 55 A34 36 0 0 1 94 55 L94 62 L26 62 Z" fill="' + accent + '"/>' +
          '<rect x="82" y="55" width="30" height="9" rx="4.5" fill="' + accent + '"/>' +
          '<circle cx="60" cy="20" r="5" fill="#ffffff" opacity=".45"/>';
      case 5: // saç bandı
        return cap +
          '<path d="M30 45 Q60 29 90 45 L90 54 Q60 38 30 54 Z" fill="' + accent + '"/>';
      case 6: // yan perçem
        return cap +
          '<path d="M30 42 Q52 22 86 34 Q74 30 62 36 Q46 44 36 58 Q28 52 30 42 Z" fill="' + hair + '"/>';
      default: // bere
        return '<path d="M27 56 A33 36 0 0 1 93 56 L93 63 L27 63 Z" fill="' + accent + '"/>' +
          '<rect x="27" y="55" width="66" height="9" rx="4" fill="#ffffff" opacity=".28"/>' +
          '<circle cx="60" cy="14" r="10" fill="' + accent + '"/>';
    }
  }

  function accessory(kind) {
    if (kind === 1) {
      return '<g fill="none" stroke="#2b2b33" stroke-width="3.5">' +
        '<rect x="37" y="50" width="21" height="17" rx="8"/>' +
        '<rect x="62" y="50" width="21" height="17" rx="8"/>' +
        '<path d="M58 58h4"/></g>';
    }
    if (kind === 2) {
      return '<path d="M22 56 A38 42 0 0 1 98 56" fill="none" stroke="#2b2b33" ' +
        'stroke-width="7" stroke-linecap="round"/>' +
        '<rect x="15" y="52" width="13" height="25" rx="6.5" fill="#2b2b33"/>' +
        '<rect x="92" y="52" width="13" height="25" rx="6.5" fill="#2b2b33"/>';
    }
    return "";
  }

  window.tayfaPP = function (seed) {
    const rnd = hash(String(seed == null ? "tayfa" : seed));
    const pick = (a) => a[Math.floor(rnd() * a.length)];
    const bg = pick(BG);
    const skin = pick(SKIN);
    const hair = pick(HAIR);
    const shirt = pick(SHIRT);
    const accent = pick(ACCENT);
    const style = Math.floor(rnd() * 8);
    const r1 = rnd();
    const acc = r1 < 0.2 ? 1 : r1 < 0.4 ? 2 : 0;

    const hairBack = style === 1
      ? '<ellipse cx="60" cy="64" rx="37" ry="42" fill="' + hair + '"/>'
      : "";

    const svg =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 120">' +
      '<defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1">' +
      '<stop offset="0" stop-color="' + bg[0] + '"/>' +
      '<stop offset="1" stop-color="' + bg[1] + '"/></linearGradient></defs>' +
      '<rect width="120" height="120" fill="url(#g)"/>' +
      hairBack +
      '<rect x="52" y="80" width="16" height="18" rx="6" fill="' + skin + '"/>' +
      '<path d="M22 120 Q22 96 46 92 L74 92 Q98 96 98 120 Z" fill="' + shirt + '"/>' +
      '<ellipse cx="60" cy="56" rx="30" ry="33" fill="' + skin + '"/>' +
      frontHair(style, hair, accent) +
      '<circle cx="41" cy="67" r="5" fill="#ff6b8a" opacity=".35"/>' +
      '<circle cx="79" cy="67" r="5" fill="#ff6b8a" opacity=".35"/>' +
      '<path d="M41 47 q7 -4 14 -1" stroke="#2b2b33" stroke-width="3" fill="none" stroke-linecap="round"/>' +
      '<path d="M65 46 q7 -3 14 1" stroke="#2b2b33" stroke-width="3" fill="none" stroke-linecap="round"/>' +
      '<circle cx="48" cy="58" r="4.5" fill="#2b2b33"/>' +
      '<circle cx="72" cy="58" r="4.5" fill="#2b2b33"/>' +
      '<circle cx="49.5" cy="56.5" r="1.5" fill="#ffffff"/>' +
      '<circle cx="73.5" cy="56.5" r="1.5" fill="#ffffff"/>' +
      '<path d="M51 71 q9 8 18 0" stroke="#2b2b33" stroke-width="3.5" fill="none" stroke-linecap="round"/>' +
      accessory(acc) +
      "</svg>";

    return "data:image/svg+xml," + encodeURIComponent(svg);
  };
})();

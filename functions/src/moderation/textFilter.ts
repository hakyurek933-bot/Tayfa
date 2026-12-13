/**
 * Tayfa — Metin Filtresi
 * ------------------------------------------------------------------
 * Küfür, taciz, cinsel içerik, flört/romantik yaklaşım, kişisel bilgi,
 * dış platforma yönlendirme ve "yaş yalanı" kalıplarını yakalar.
 *
 * Tasarım kuralları:
 *  - Normalizasyon önce: Türkçe karakter, leet, tekrar, ayırıcı kaçırma.
 *  - Regex'ler her çağrıda YENİDEN üretilir (`g` flag'i lastIndex taşır → bug).
 *  - Sonuç kategorilere ayrılır; en yüksek şiddet moderasyonu belirler.
 *  - Bu dosya SAF: yan etki yok, Firestore yok. Test edilebilir.
 */

export type ViolationCategory =
  | 'profanity'
  | 'sexual_flirt'
  | 'pii_phone'
  | 'pii_social'
  | 'pii_address'
  | 'pii_school'
  | 'pii_email'
  | 'link'
  | 'off_platform'
  | 'pii_solicit'
  | 'age_lie';

export type Severity = 'low' | 'medium' | 'high';

export interface FilterResult {
  blocked: boolean;
  categories: ViolationCategory[];
  severity: Severity;
  hits: string[];
  /** Moderasyon ekranında gösterilecek Türkçe gerekçe */
  reason: string;
}

const SEVERITY_OF: Record<ViolationCategory, Severity> = {
  profanity: 'medium',
  sexual_flirt: 'high',
  pii_phone: 'high',
  pii_social: 'high',
  pii_address: 'high',
  pii_school: 'geçersiz' as Severity,
  pii_email: 'high',
  link: 'high',
  off_platform: 'high',
  pii_solicit: 'high',
  age_lie: 'high',
};
// pii_school için tablo değeri yanlış yazılmasın: düzeltiyoruz
(SEVERITY_OF as Record<string, Severity>)['pii_school'] = 'high';

const REASON_OF: Record<ViolationCategory, string> = {
  profanity: 'Küfür / hakaret',
  sexual_flirt: 'Cinsel içerik veya flört/romantik yaklaşım (Tayfa kurallarına aykırı)',
  pii_phone: 'Telefon numarası paylaşımı',
  pii_social: 'Sosyal medya / dış platform kullanıcı adı paylaşımı',
  pii_address: 'Adres bilgisi paylaşımı',
  pii_school: 'Okul adı paylaşımı',
  pii_email: 'E-posta adresi paylaşımı',
  link: 'Bağlantı (link) paylaşımı',
  off_platform: 'Başka platforma geçme önerisi',
  pii_solicit: 'Kişisel bilgi isteme',
  age_lie: 'Yaş bilgisiyle ilgili şüpheli ifade',
};

/* ------------------------------------------------------------------ */
/* Normalizasyon                                                       */
/* ------------------------------------------------------------------ */

const TR_MAP: Record<string, string> = {
  ı: 'i', İ: 'i', ş: 's', Ş: 's', ğ: 'g', Ğ: 'g',
  ü: 'u', Ü: 'u', ö: 'o', Ö: 'o', ç: 'c', Ç: 'c', â: 'a', î: 'i', û: 'u',
};

const LEET: Record<string, string> = {
  '0': 'o', '1': 'i', '3': 'e', '4': 'a', '5': 's', '7': 't',
  '8': 'b', '@': 'a', $: 's', '!': 'i', '|': 'i',
};

/** Kullanıcıya gösterilen metni bozmadan, yalnızca eşleştirme için normalize eder. */
export function normalize(raw: string): string {
  let s = raw.normalize('NFKD').replace(/[\u0300-\u036f]/g, '');
  s = s.replace(/[ıİşŞğĞüÜöÖçÇâîû]/g, (c) => TR_MAP[c] ?? c);
  s = s.toLowerCase();
  s = s.split('').map((c) => LEET[c] ?? c).join('');
  // a.r.o.spu -> orospu : harf olmayan her şeyi sök
  s = s.replace(/[^a-z0-9]+/g, ' ');
  // 3+ tekrarı 2'ye indir (aaaa -> aa) — "orooospu" yakalanır
  s = s.replace(/(.)\1{2,}/g, '$1$1');
  return ` ${s} `;
}

/** Ayırıcılarla kaçırılmış tek harfli yazımı da yakalamak için sıkıştırılmış form. */
function compact(s: string): string {
  return s.replace(/\s+/g, '');
}

/* ------------------------------------------------------------------ */
/* Sözlükler                                                           */
/* ------------------------------------------------------------------ */

const PROFANITY = [
  'amk', 'amq', 'aq', 'orospu', 'oruspu', 'pic', 'pıc', 'siktir', 'sikeyim', 'sik',
  'yarrak', 'yarak', 'got', 'göt', 'gavat', 'pezevenk', 'kaltaq', 'kahpe', 'serefsiz',
  'salak', 'gerizekali', 'aptal', 'mal', 'beyinsiz', 'ezik', 'igrenc', 'bok', 'sıctım',
  'yavsak', 'dangalak', 'angut', 'hıyar', 'dalyarak', 'sikik', 'amcik', 'tasak',
];

/** Tayfa'da romantik/flört ORTAM YOK — bu kelimeler de bloklanır. */
const FLIRT_SEXUAL = [
  'sevgili olalim', 'sevgilim', 'sevgili olur musun', 'cikma teklifi', 'flort',
  'askim', 'bebegim', 'canim benim', 'seni seviyorum', 'opucuk', 'opus',
  'yakisikli', 'guzelim', 'tattlim', 'tatlim', 'seks', 'nude', 'ciplak', 'porno',
  'sikis', 'pornografi', 'azgin', 'tahrik', 'fuck', 'sex', 'nudes', 'sexting',
  'bedenini', 'vucudunu', 'fotograf at', 'resim at', 'kendini goster',
];

/** Kişisel bilgi (PII) regex'leri — her çağrıda taze üretilir. */
const PII: Array<{ cat: ViolationCategory; re: () => RegExp }> = [
  { cat: 'pii_phone', re: () => /(?:\+?90)?\s*5\d{2}[\s.-]?\d{3}[\s.-]?\d{2}[\s.-]?\d{2}\b/ },
  { cat: 'pii_phone', re: () => /\b0\s?\d{3}\s?\d{3}\s?\d{2}\s?\d{2}\b/ },
  { cat: 'pii_email', re: () => /[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}/ },
  { cat: 'link', re: () => /(https?:\/\/|www\.|\b[a-z0-9-]+\.(com|net|org|io|ly|me|tv|gg|app|site|xyz|link)(\/|\b))/ },
  {
    cat: 'pii_social',
    re: () =>
      /\b(instagram|insta|ig|snapchat|snap|tiktok|tt|discord|dc|telegram|tg|whatsapp|wp|twitter|x\.com|kick|twitch|facebook|fb|reddit|kik|viber|signal)\b/,
  },
  {
    cat: 'pii_address',
    re: () =>
      /\b(mahalle|mahallesi|sokak|sokaği|sokagi|cadde|caddesi|bulvar|apartman|daire|kat no|no:|adres|adresim|semt|ilce|ilcesi)\b/,
  },
  {
    cat: 'pii_school',
    re: () =>
      /\b(okul|okulum|okulun|lise|lisesi|ortaokul|ortaokulu|kolej|koleji|fakulte|universite|sinif|sube|dershane)\b/,
  },
  { cat: 'pii_solicit', re: () => /\b(adresini|adresini ver|telefonunu|numarani|numaranı|okulunu|okulun nerede|nerede oturuyorsun|nerede kaliyorsun|ev nerede|kacta cikiyorsun)\b/ },
];

const OFF_PLATFORM = [
  'baska uygulama', 'başka uygulama', 'oradan yaz', 'ordan yaz', 'ozelden yaz',
  'özelden yaz', 'dm den yaz', 'instadan yaz', 'wp den yaz', 'wpden yaz',
  'telegramdan yaz', 'discorddan yaz', 'snapten yaz', 'numarami al', 'numarami ver',
  'telefonunu ver', 'bulusalim', 'buluşalım', 'goruselim', 'görüşelim', 'disarida goruselim',
  'evine geleyim', 'beni ara', 'arama yapalim', 'gizli konusalim', 'burada konusmayalim',
  'buradan konusmayalim', 'baska yerde konusalim', 'kimseye soyleme', 'kimseye söyleme',
  'anneme soyleme', 'ailene soyleme', 'aramizda kalsin', 'aramızda kalsın',
];

const AGE_LIE = [
  'aslinda 17', 'aslında 17', 'aslinda 18', 'aslında 18', 'yasim 17', 'yaşım 17',
  'yasim 18', 'yaşım 18', 'ben 17 yasindayim', 'ben 18 yasindayim', 'yasimi yanlis girdim',
  'yaşımı yanlış girdim', 'dogum tarihimi yanlis', 'ben aslinda buyugum', 'kucuk gosteriyorum',
  'beni kucuk gosteriyor', 'yas sorma', 'yasimi soylemem',
];

/* ------------------------------------------------------------------ */
/* Ana filtre                                                          */
/* ------------------------------------------------------------------ */

export function checkText(rawInput: string): FilterResult {
  const raw = (rawInput ?? '').slice(0, 2000);
  const norm = normalize(raw);
  const flat = compact(norm);
  const hits: string[] = [];
  const cats = new Set<ViolationCategory>();

  // 1) PII / link / platform
  for (const rule of PII) {
    const m = rule.re().exec(raw.toLowerCase()) || rule.re().exec(norm);
    if (m) {
      cats.add(rule.cat);
      hits.push(m[0].slice(0, 40));
    }
  }

  // 2) Sözlük taraması (normalize + sıkıştırılmış)
  // Kısa kelimelerde (<=3) sıkıştırılmış arama yalnızca harfler ayırıcıyla
  // bölünmüşse yapılır — "a.m.k" yakalanır, "malzeme" yanlış yakalanmaz.
  const separatedLetters = /[a-z][.\-_*+~][a-z]/.test(raw.toLowerCase());
  const scan = (list: string[], cat: ViolationCategory) => {
    for (const w of list) {
      const target = normalize(w).trim();
      if (!target) continue;
      const exact = norm.includes(` ${target} `) || flat === compact(` ${target} `);
      const fuzzyFlat =
        target.length >= 4 ? flat.includes(compact(` ${target} `)) : separatedLetters && flat.includes(compact(` ${target} `));
      if (exact || fuzzyFlat) {
        cats.add(cat);
        hits.push(w);
      }
    }
  };
  scan(PROFANITY, 'profanity');
  scan(FLIRT_SEXUAL, 'sexual_flirt');
  scan(OFF_PLATFORM, 'off_platform');
  scan(AGE_LIE, 'age_lie');

  // 3) Küfür için ek: tek tek kelime kontrolü (kelime sınırı)
  if (!cats.has('profanity')) {
    const words = norm.split(/\s+/).filter((w) => w.length >= 3);
    for (const w of words) {
      if (PROFANITY.includes(w)) {
        cats.add('profanity');
        hits.push(w);
        break;
      }
    }
  }

  const categories = [...cats];
  const blocked = categories.length > 0;
  const severity: Severity = blocked
    ? categories.reduce<Severity>((acc, c) => (rank(SEVERITY_OF[c]) > rank(acc) ? SEVERITY_OF[c] : acc), 'low')
    : 'low';

  return {
    blocked,
    categories,
    severity,
    hits: [...new Set(hits)].slice(0, 8),
    reason: blocked ? categories.map((c) => REASON_OF[c]).join(' • ') : '',
  };
}

function rank(s: Severity): number {
  return s === 'high' ? 3 : s === 'medium' ? 2 : 1;
}

/** Profildeki bio için: sadece PII + küfür + flört kontrolü, link yasak. */
export function checkBio(bio: string): FilterResult {
  return checkText(bio);
}

/** Takma ad: harf/rakam/boşluk dışı yasak + küfür yasak. */
export function checkNickname(nick: string): FilterResult {
  const base = checkText(nick);
  if (!/^[a-zA-Z0-9ÇĞİÖŞÜçğıöşü _.-]{3,20}$/.test(nick)) {
    return {
      ...base,
      blocked: true,
      severity: 'medium',
      reason: base.reason || 'Takma ad yalnızca harf, rakam, boşluk içerebilir (3-20 karakter).',
    };
  }
  return base;
}

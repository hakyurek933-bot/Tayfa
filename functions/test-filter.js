const { checkText } = require('./lib/moderation/textFilter.js');

const cases = [
  'Selam, satranç oynuyor musun?',
  'Numaram 0555 123 45 67 yaz',
  'instagram: tayfa_kral',
  'https://discord.gg/abc',
  'seni seviyorum aşkım',
  'orospu çocuğu',
  'o.r.o.s.p.u',
  'okulum Atatürk Lisesi 10-A',
  'aslında 17 yaşındayım',
  'başka uygulamadan yaz telegram',
  'adresini ver',
  'annem izin verdi çok iyi arkadaş oluruz',
  'a.m.k',
  'adam akıllı bir soru soracağım',
  'malzeme listesi hazır',
  'Python öğreniyorum, proje fikrin var mı?',
];

let pass = 0;
for (const c of cases) {
  const r = checkText(c);
  console.log(
    (r.blocked ? 'BLOCK' : '  ok ').padEnd(6),
    r.categories.join(',').padEnd(24),
    '|',
    c
  );
  if (r.blocked) pass++;
}
console.log('\nblocked:', pass, '/', cases.length);

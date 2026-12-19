// Vocabulary starts with village landmarks and utilities. Match complete terms only.
const groups = [
  'water पानी पानीं जल paani pani नल nal tap',
  'pipe पाइप pipeline लाइन पाइपलाइन',
  'leak leaking broken leakages टूट टूटी टूटा टूटे tut tuta toota रिसाव बह',
  'school स्कूल विद्यालय vidyalaya skool',
  'govt government sarkari सरकारी राजकीय',
  'temple मंदिर mandir',
  'market bazaar बाजार बाज़ार bajar',
  'bus बस',
  'stand स्टैंड stop',
  'road सड़क सडक sadak गली gali',
  'pothole potholes गड्ढा गड्ढे gaddha',
  'light lights लाइट बत्ती streetlight',
  'power बिजली bijli electricity',
  'drain drainage नाली नाला nali nala',
  'garbage waste trash कचरा kachra',
  'blocked blockage जाम बंद band',
  'supply सप्लाई आपूर्ति',
  'no not nahi nhi nahin नहीं नही बन्द unavailable',
  'low कम kam',
  'pressure दबाव प्रेशर',
  'dirty गंदा गंदगी ganda',
  'pump handpump हैंडपंप',
];
const landmarks = new Set(['school','temple','market','bus','stand','pump']);
const aliases = new Map(
  groups.flatMap((g) =>
    g
      .normalize('NFC')
      .split(' ')
      .map((k) => [k, g.split(' ')[0]]),
  ),
);
const skip = new Set(
  'a the an is in at to of and near next by ke ki ka hai ho gyi gayi gaya se raha paas pass samne है के का की से में गया गई पास सामने रहा पर हो'.split(
    ' ',
  ),
);
function terms(value) {
  const words =
    value
      .toLowerCase()
      .normalize('NFC')
      .match(/[\p{L}\p{M}\p{N}]+/gu) || [];
  return new Set(words.filter((w) => !skip.has(w)).map((w) => aliases.get(w) || w));
}
export function rank(text, issues, search = false, keep = search ? issues.length : 3, cache) {
  const q = terms(text);
  if (!q.size) return [];
  const tokens = [...q];
  const locations=tokens.filter(w=>landmarks.has(w));
  return issues
    .map((issue) => {
      const prepared = cache?.get(issue);
      const words = prepared?.words ?? terms(
        search
          ? [
              issue.description,
              issue.category,
              issue.village,
              issue.ticket,
              issue.ref,
              issue.place,
            ].join(' ')
          : [issue.description, issue.place].join(' '),
      );
      let shared = 0;
      for (const word of tokens) if (words.has(word)) shared++;
      const place = prepared?.place ?? terms(issue.place || '');
      if (cache && !prepared) cache.set(issue,{words,place});
      const locationMatch = locations.length
        ? locations.some(w => words.has(w))
        : tokens.some(w => place.has(w) && !aliases.has(w));
      return { issue, shared, locationMatch, score: shared / Math.sqrt(Math.max(1, words.size * q.size)) };
    })
    .filter((m) =>
      search
        ? m.shared >= Math.min(q.size, 2)
        : m.shared >= Math.min(q.size, 2) &&
          (m.score >= 0.28 || (m.shared >= 2 && m.shared / q.size >= 0.5)),
    )
    .sort((a, b) => Number(b.locationMatch) - Number(a.locationMatch) || b.score - a.score || b.issue.affected - a.issue.affected)
    .slice(0, keep)
    .map((m) => m.issue);
}

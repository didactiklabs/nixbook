// nixbook: searching a book's text and the time it takes to read, without the page:
// plain functions, tested at each build (text-tools.test.mjs). Used by book-text.js.

const textTools = (() => {
  const CJK = /[぀-ヿ㐀-鿿가-힯豈-﫿]/;
  const SAME = {
    "‘": "'",
    "’": "'",
    "“": '"',
    "”": '"',
    "„": '"',
    "–": "-",
    "—": "-",
    "‑": "-",
    đ: "d",
    Đ: "d",
  };

  // What a letter is searched as: no case, no accent, straight quotes. One for one, so
  // that a place in the folded text is the same place in the text. Only the accents of
  // Latin: taken apart, a Japanese が is a か with its mark
  const folded = new Map();
  function foldChar(char) {
    let result = folded.get(char);
    if (result !== undefined) return result;
    const code = char.charCodeAt(0);
    result = SAME[char] ?? char;
    if (code >= 0xff01 && code <= 0xff5e)
      result = String.fromCharCode(code - 0xfee0);
    const apart = result.normalize("NFD");
    if (/^.[̀-ͯ]/.test(apart)) result = apart[0];
    const lower = result.toLowerCase();
    if (lower.length == 1) result = lower;
    folded.set(char, result);
    return result;
  }

  function fold(text) {
    let result = "";
    for (let i = 0; i < text.length; i++) result += foldChar(text[i]);
    return result;
  }

  // Every place of the words, in the order of the book
  function find(sections, query, limit = Infinity) {
    const words = fold(query.replace(/\s+/g, " ").trim());
    const hits = [];
    if (!words) return hits;
    for (const section of sections) {
      let from = section.folded.indexOf(words);
      while (from >= 0) {
        if (hits.length >= limit) return hits;
        hits.push({ section: section.index, from, to: from + words.length });
        from = section.folded.indexOf(words, from + words.length);
      }
    }
    return hits;
  }

  // The words with what is around them, cut between two words where there are some
  function around(text, { from, to }, before = 50, after = 90) {
    let start = Math.max(0, from - before);
    let end = Math.min(text.length, to + after);
    const space = text.indexOf(" ", start);
    if (start > 0 && space >= 0 && space < from) start = space + 1;
    const last = text.lastIndexOf(" ", end);
    if (end < text.length && last > to) end = last;
    return {
      before: (start > 0 ? "…" : "") + text.slice(start, from),
      found: text.slice(from, to),
      after: text.slice(to, end) + (end < text.length ? "…" : ""),
    };
  }

  // Characters a minute. Japanese and the like say more in each, and a learner is slow
  const PACES = {
    latin: { usual: 1300, slowest: 150, fastest: 3500 },
    cjk: { usual: 400, slowest: 10, fastest: 1800 },
  };
  const MINUTE = 60000;
  const USUAL_FOR = 2; // minutes the usual pace counts for, beside your own
  const KEPT = 30; // minutes of reading your pace is made of: the latest ones

  function kindOf(text) {
    let cjk = 0;
    let all = 0;
    const step = Math.max(1, Math.floor(text.length / 2000));
    for (let i = 0; i < text.length; i += step) {
      if (text[i] == " ") continue;
      all++;
      if (CJK.test(text[i])) cjk++;
    }
    return all && cjk / all > 0.3 ? "cjk" : "latin";
  }

  // A page read, added to your pace. Leafed through, or left open: not reading
  function addPage(pace, kind, chars, ms) {
    const { slowest, fastest } = PACES[kind];
    const speed = (chars / ms) * MINUTE;
    if (chars < 80 || !(speed >= slowest && speed <= fastest)) return pace;
    const sum = { chars: (pace?.chars ?? 0) + chars, ms: (pace?.ms ?? 0) + ms };
    const share = Math.min(1, (KEPT * MINUTE) / sum.ms);
    return { chars: sum.chars * share, ms: sum.ms * share };
  }

  function minutes(pace, kind, chars) {
    const read = (pace?.chars ?? 0) + PACES[kind].usual * USUAL_FOR;
    const time = (pace?.ms ?? 0) / MINUTE + USUAL_FOR;
    return (chars * time) / read;
  }

  function said(time) {
    const whole = Math.round(time);
    if (whole < 1) return "Under a minute";
    if (whole < 60) return `${whole} min`;
    // Hours ahead aren't known to the minute
    const rounded = Math.round(whole / 5) * 5;
    const rest = rounded % 60;
    return `${Math.floor(rounded / 60)} h${rest ? ` ${rest} min` : ""}`;
  }

  return { CJK, fold, find, around, kindOf, addPage, minutes, said };
})();

// Small Vietnamese intent classifier. Fit once per Functions worker.
// Each labeled example is a unit TF-IDF vector of unigrams and bigrams.
const examples = {
  overview: ['nhóm đang làm tới đâu', 'tiến độ dự án bao nhiêu phần trăm', 'tổng quan tình hình nhóm',
    'tình hình công việc', 'báo cáo tiến độ', 'dự án đến đâu rồi', 'nhóm mình đang làm tới đâu rồi'],
  risk: ['nguy cơ trễ hạn', 'có rủi ro gì', 'nhiệm vụ nào quá hạn', 'ai trễ deadline', 'chậm tiến độ',
    'việc nào đang bị kẹt', 'có kịp hạn không', 'đang trễ hạn', 'nguy cơ chậm deadline'],
  personal: ['tuần này tôi cần làm gì', 'công việc của tôi tuần này', 'tôi cần làm gì',
    'hạn của mình tuần này', 'việc của tôi', 'tôi được giao việc gì trong tuần'],
  done: ['đã hoàn thành những công việc nào', 'đã làm xong những gì', 'đã xong việc nào',
    'việc đã nghiệm thu', 'liệt kê nhiệm vụ hoàn thành', 'đã duyệt xong', 'hoàn tất những gì'],
  pending: ['còn những việc gì', 'nhiệm vụ chưa hoàn thành', 'việc nào chưa xong',
    'cần làm tiếp những gì', 'chưa làm xong', 'còn phải làm gì', 'ưu tiên việc nào'],
  review: ['việc nào chờ kiểm tra', 'nhiệm vụ cần duyệt', 'đang đợi nghiệm thu',
    'cần tôi phê duyệt', 'chờ duyệt', 'ai đã gửi duyệt'],
  workload: ['ai đang làm gì', 'phân công mỗi người', 'từng thành viên', 'khối lượng công việc',
    'ai còn nhiều việc nhất', 'nhiệm vụ của từng người', 'tiến độ từng thành viên'],
};

function normalize(value) {
  return value.toLowerCase().normalize('NFD').replace(/\p{M}/gu, '').replace(/đ/g, 'd')
    .replace(/[^a-z0-9]+/g, ' ').trim();
}
function features(value) {
  const words = normalize(value).split(' ').filter(Boolean);
  return new Set([...words, ...words.slice(1).map((word, i) => words[i] + ' ' + word)]);
}
const corpus = Object.entries(examples).flatMap(([intent, rows]) =>
  rows.map(text => ({ intent, tokens: features(text) })));
const frequencies = new Map();
for (const row of corpus) {
  for (const token of row.tokens) frequencies.set(token, (frequencies.get(token) || 0) + 1);
}
function vector(tokens) {
  const weights = new Map();
  for (const token of tokens) {
    const count = frequencies.get(token);
    if (count) weights.set(token, Math.log(1 + corpus.length / count));
  }
  const length = Math.hypot(...weights.values());
  for (const [token, weight] of weights) weights.set(token, weight / length);
  return weights;
}
const model = corpus.map(row => ({ intent: row.intent, weights: vector(row.tokens) }));
function predict(question) {
  const query = vector(features(question));
  const neighbors = model.map(({ intent, weights }) => {
    let similarity = 0;
    for (const [term, weight] of weights) similarity += weight * (query.get(term) || 0);
    return { intent, similarity };
  }).sort((a, b) => b.similarity - a.similarity).slice(0, 3);
  const votes = new Map();
  for (const { intent, similarity } of neighbors) {
    if (similarity >= 0.26) votes.set(intent, (votes.get(intent) || 0) + similarity ** 2);
  }
  return [...votes].sort((a, b) => b[1] - a[1])[0]?.[0] || 'unknown';
}

// Only search names supplied by the permission-filtered backend.
function mentionedMember(people, question) {
  const padded = ' ' + normalize(question) + ' ';
  const matches = people.filter(person => {
    const name = normalize(person.fullName || '');
    // "bao" without accents also occurs in "báo cáo" and "bao nhiêu".
    if (name === 'bao' && !/(^|\s)bảo(\s|$|[,.?!])/iu.test(question) &&
        /\bbao (cao|nhieu)\b/.test(padded)) return false;
    return name && padded.includes(' ' + name + ' ');
  });
  return matches.length === 1 ? matches[0] : null;
}

module.exports = { predict, mentionedMember };

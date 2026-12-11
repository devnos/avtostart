#!/usr/bin/env node
// Проверка русского текста на машинные признаки.
// Использование: node anti-slop-check.mjs файл.md
//                echo "текст" | node anti-slop-check.mjs

import { readFileSync } from 'node:fs';

const args = process.argv.slice(2);
const file = args.find((a) => !a.startsWith('-'));
let text;

if (file) {
  const raw = readFileSync(file, 'utf8');
  if (file.toLowerCase().endsWith('.json')) {
    const parsed = JSON.parse(raw);
    if (Array.isArray(parsed.blocks)) {
      // формат поста Threads: поле blocks
      text = parsed.blocks.join('\n\n');
    } else if (typeof parsed.text === 'string') {
      // формат поста Telegram: html в поле text
      text = parsed.text
        .replace(/<br\s*\/?>/gi, '\n')
        .replace(/<\/p>/gi, '\n')
        .replace(/<[^>]+>/g, '')
        .replace(/&quot;/g, '"')
        .replace(/&amp;/g, '&')
        .replace(/&lt;/g, '<')
        .replace(/&gt;/g, '>')
        .replace(/\u00a0/g, ' ');
    } else {
      text = raw;
    }
  } else {
    text = raw;
  }
} else {
  text = readFileSync(0, 'utf8');
}

const findings = [];

const chars = [
  ['\u2014', 'длинное тире'],
  ['\u2013', 'среднее тире'],
  ['\u00ab', 'кавычка-ёлочка'],
  ['\u00bb', 'кавычка-ёлочка'],
  ['\u201c', 'фигурная кавычка'],
  ['\u201d', 'фигурная кавычка'],
  ['\u2018', 'фигурный апостроф'],
  ['\u2019', 'фигурный апостроф'],
];

const phrases = [
  'важно отметить',
  'стоит отметить',
  'стоит подчеркнуть',
  'следует понимать',
  'таким образом',
  'в заключение',
  'подводя итог',
  'в современном мире',
  'в наше время',
  'ни для кого не секрет',
  'давайте разберёмся',
  'давайте разберемся',
  'играет ключевую роль',
  'играет важную роль',
  'служит свидетельством',
  'знаковая веха',
  'ключевой',
  'неотъемлем',
  'инновацион',
  'уникальн',
  'в рамках',
  'на сегодняшний день',
  'осуществля',
  'является',
  'данный',
  'данная',
  'данные',
  'демонстрир',
  'подчёркива',
  'подчеркива',
  'раскрыва',
  'надеюсь, это помогло',
  'хотите, я продолжу',
  'как языковая модель',
];

const lines = text.split(/\r?\n/);

lines.forEach((line, index) => {
  const n = index + 1;
  for (const [ch, name] of chars) {
    if (line.includes(ch)) findings.push(`${n}: ${name}`);
  }
  const low = line.toLowerCase();
  for (const p of phrases) {
    if (low.includes(p)) findings.push(`${n}: штамп "${p}"`);
  }
  if (/^[\p{Emoji_Presentation}\p{Extended_Pictographic}]/u.test(line.trim())) {
    findings.push(`${n}: эмодзи в начале строки`);
  }
});

// отрицательный параллелизм: не X, а Y / это не просто X, это Y
const negParallel = /не\s+[^.,!?]{2,40},\s*(а|это)\s+/gi;
let m;
while ((m = negParallel.exec(text)) !== null) {
  findings.push(`параллелизм: "${m[0].trim().slice(0, 60)}"`);
}

// ровный ритм: все предложения почти одной длины
const sentences = text
  .replace(/\s+/g, ' ')
  .split(/(?<=[.!?])\s+/)
  .filter((s) => s.split(/\s+/).length >= 4);

if (sentences.length >= 6) {
  const lengths = sentences.map((s) => s.split(/\s+/).length);
  const min = Math.min(...lengths);
  const max = Math.max(...lengths);
  if (max - min <= 6) {
    findings.push(`ритм: все ${sentences.length} предложений от ${min} до ${max} слов, нет коротких и длинных`);
  }
}

if (findings.length === 0) {
  console.log('OK: машинных признаков не найдено');
  process.exit(0);
}

const unique = [...new Set(findings)];
for (const f of unique) console.log(f);
console.log(`Всего замечаний: ${unique.length}`);
process.exit(1);

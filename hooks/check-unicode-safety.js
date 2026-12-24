#!/usr/bin/env node
'use strict';

/**
 * check-unicode-safety.js — 偵測不可見字元注入向量
 *
 * 移植自 ECC scripts/ci/check-unicode-safety.js（MIT）：
 * https://github.com/affaan-m/ECC/blob/main/scripts/ci/check-unicode-safety.js
 *
 * 與原始版的差異（見 todo/spec/借用Unicode安全檢查器.md）：
 * 1. 移除 emoji 攔截與 targetedReplacements —— 那是 ECC 自己的 repo 風格政策，
 *    會把 dispatch 派工單的狀態詞彙（✅ 完成 / ⏸️ 暫停 / ⚠️ Merge失敗）判為違規。
 * 2. 移除 --write 自動改寫模式 —— 安全檢查不應自動改寫使用者檔案。
 * 3. U+FE0E/FE0F 與 U+200D 加入語境判斷 —— 合法 emoji 序列不攔截。
 * 4. 改為單檔模式，支援 PostToolUse hook 的 stdin JSON 與 CLI 兩種呼叫。
 *
 * ponytail: stdlib: 僅用 fs + 內建 Unicode property escapes | upgrade if: 需要
 * 完整 grapheme cluster 切分時，改用 Intl.Segmenter
 *
 * 退出碼：0 = 通過（或本工具自身故障），1 = 發現違規
 *
 * 本工具**永不回傳 2**。Claude Code 的 hook exit 2 語意是「阻擋工具呼叫」，
 * 安全檢查失效必須 fail-open，不得癱瘓主流程。詳見 T-010。
 */

const fs = require('fs');

// 只檢查文字類檔案（沿用 ECC 白名單）
const TEXT_EXTENSIONS = new Set([
  '.md', '.mdx', '.txt', '.js', '.cjs', '.mjs', '.ts', '.tsx', '.jsx',
  '.json', '.toml', '.yml', '.yaml', '.sh', '.bash', '.zsh', '.ps1',
  '.py', '.rs',
]);

/**
 * 危險不可見字元。每一條都對應真實的攻擊向量，說明見各行註解。
 * 注意：U+200D（ZWJ）與 U+FE0E/FE0F（VS15/16）不在此，改由語境判斷處理。
 */
function isDangerousInvisibleCodePoint(cp) {
  return (
    // U+200B/200C zero-width space / non-joiner — 隱藏字元
    (cp >= 0x200b && cp <= 0x200c)
    // U+2060 word joiner — 零寬度
    || cp === 0x2060
    // U+FEFF BOM — 出現在檔案開頭以外的位置即為隱藏字元
    || cp === 0xfeff
    // U+202A–202E bidi embeddings（LRE..PDF）— 視覺順序偽造，
    // 可讓原始碼／檔名的顯示順序與實際位元組順序不符
    || (cp >= 0x202a && cp <= 0x202e)
    // U+2066–2069 bidi isolates（LRI..PDI）— 同上
    || (cp >= 0x2066 && cp <= 0x2069)
    // U+FE00–FE0D variation selectors 1-14 — CJK 異體字選擇器，
    // 但在一般文件中為隱藏字元。VS15/16 另行語境判斷。
    || (cp >= 0xfe00 && cp <= 0xfe0d)
    // U+E0100–E01EF variation selectors supplement — 隱藏字元
    || (cp >= 0xe0100 && cp <= 0xe01ef)
    // U+E0000–E007F Unicode Tag block —— 最關鍵。
    // Unicode 3.1 提出作語言標記，5.1 起已廢棄，無任何合法用途。
    // 這是 ASCII smuggling / Tag smuggling 的標準向量：攻擊者把指令
    // 藏進看似純 ASCII 的字串（PR 描述、SKILL.md、frontmatter），
    // LLM 讀得到隱藏位元組，人類審查者什麼都看不見。
    || (cp >= 0xe0000 && cp <= 0xe007f)
    // U+180E Mongolian vowel separator — Unicode 6.3 起改列格式控制字元，
    // 零寬度，常用於同形異義（homograph）攻擊
    || cp === 0x180e
    // U+115F/1160 Hangul choseong/jungseong filler — 零寬度填充字元
    || cp === 0x115f
    || cp === 0x1160
    // U+3164 Hangul filler — 曾用於 Discord / Twitter 夾帶攻擊
    || cp === 0x3164
    // U+2061–2064 invisible math operators — 零寬度，數學排版外無合法用途
    || (cp >= 0x2061 && cp <= 0x2064)
  );
}

const EXTENDED_PICTOGRAPHIC = /\p{Extended_Pictographic}/u;

function isPictographic(cp) {
  if (cp === undefined) return false;
  return EXTENDED_PICTOGRAPHIC.test(String.fromCodePoint(cp));
}

/**
 * 掃描文字，回傳違規清單。
 *
 * 語境判斷的兩個例外（不判違規）：
 * - U+FE0E/FE0F：緊接在 emoji base 之後，是合法的 presentation selector（⚠️ = U+26A0 U+FE0F）
 * - U+200D：前後皆為 emoji，是合法的 ZWJ sequence（👨‍💻 = U+1F468 U+200D U+1F4BB）
 */
function scanText(text) {
  const violations = [];
  const points = Array.from(text, ch => ch.codePointAt(0));

  let line = 1;
  let column = 1;

  for (let i = 0; i < points.length; i += 1) {
    const cp = points[i];

    if (cp === 0x0a) {
      line += 1;
      column = 1;
      continue;
    }

    let dangerous = isDangerousInvisibleCodePoint(cp);

    // 例外 1：emoji presentation selector
    if (!dangerous && (cp === 0xfe0e || cp === 0xfe0f)) {
      dangerous = !isPictographic(points[i - 1]);
    }

    // 例外 2：emoji ZWJ sequence
    if (!dangerous && cp === 0x200d) {
      dangerous = !(isPictographic(points[i - 1]) && isPictographic(points[i + 1]));
    }

    // 例外 3：BOM 出現在檔案第一個字元是合法的
    if (dangerous && cp === 0xfeff && i === 0) {
      dangerous = false;
    }

    if (dangerous) {
      violations.push({
        line,
        column,
        codePoint: `U+${cp.toString(16).toUpperCase().padStart(4, '0')}`,
      });
    }

    column += 1;
  }

  return violations;
}

function hasTextExtension(filePath) {
  const dot = filePath.lastIndexOf('.');
  if (dot < 0) return false;
  return TEXT_EXTENSIONS.has(filePath.slice(dot).toLowerCase());
}

function scanFile(filePath) {
  if (!hasTextExtension(filePath)) return null;
  if (!fs.existsSync(filePath) || !fs.statSync(filePath).isFile()) return null;
  return scanText(fs.readFileSync(filePath, 'utf8'));
}

function report(filePath, violations) {
  process.stderr.write(`[unicode-safety] 偵測到不可見字元注入風險：${filePath}\n`);
  for (const v of violations) {
    process.stderr.write(`  ${v.codePoint}  行 ${v.line} 列 ${v.column}\n`);
  }
  process.stderr.write('\n  這些字元人眼不可見，但會被 LLM 讀取，是 prompt injection 的常見載體。\n');
  process.stderr.write('  請確認來源後移除，或改用可見的等效字元。\n');
}

/** 從 PostToolUse hook 的 stdin JSON 取檔案路徑（沿用 ja-vocab-check-wrapper.sh 的慣例） */
function filePathFromStdin() {
  let raw = '';
  try {
    raw = fs.readFileSync(0, 'utf8');
  } catch {
    return '';
  }
  if (!raw.trim()) return '';
  try {
    const input = JSON.parse(raw);
    const ti = input.tool_input || {};
    return ti.file_path || ti.filePath || '';
  } catch {
    return '';
  }
}

function main() {
  const args = process.argv.slice(2);
  const filePath = args.length > 0 ? args[0] : filePathFromStdin();

  // 無檔案路徑（非檔案類工具呼叫）→ 跳過，不干擾 hook 流程
  if (!filePath) return 0;

  const violations = scanFile(filePath);
  if (violations === null) return 0;
  if (violations.length === 0) return 0;

  report(filePath, violations);
  return 1;
}

if (require.main === module) {
  try {
    process.exit(main());
  } catch (err) {
    // fail-open（T-010）：exit 2 會阻擋工具呼叫，本腳本自身故障不該有這種殺傷力
    process.stderr.write(`[unicode-safety] 執行錯誤（已略過檢查）：${err.message}\n`);
    process.exit(0);
  }
}

module.exports = { scanText, scanFile, isDangerousInvisibleCodePoint };

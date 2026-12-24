#!/usr/bin/env node
'use strict';

/**
 * destructive-check.js — 破壞性 shell 指令告警與 zsh 修飾符陷阱提醒
 *
 * 供既有 guard 腳本呼叫的薄 CLI。破壞性判定邏輯在 ecc-lib/destructive-command.js；
 * 未命中破壞性規則時，額外檢查 Bash 指令是否誤寫 zsh 參數修飾符（T-047），
 * 命中時於 stdout 輸出 PreToolUse additionalContext JSON 提醒模型（exit 0，不攔截）。
 *
 * 用法：
 *   destructive-check.js "git push --force"     # 直接判定字串
 *   echo '<hook JSON>' | destructive-check.js   # 從 hook stdin 取 command
 *
 * 退出碼：0 = 未偵測到破壞性操作（或本工具自身故障；含 zsh 提醒），1 = 偵測到破壞性操作
 *
 * 本工具**永不回傳 2**。Claude Code 的 hook exit 2 語意是「阻擋工具呼叫」，
 * 而本腳本掛在 PreToolUse[Bash]——自身故障若回傳 2，會擋下全域所有 Bash。
 * 安全檢查失效必須 fail-open，不得癱瘓主流程。詳見 T-010。
 *
 * 設計取捨：本工具**只告警、不阻擋**。上游 GateGuard 的 deny 行為會攔截
 * 工具呼叫並要求先陳述事實，侵入性過高；且其 PreToolUse[Bash] 掛載點與
 * 本機 RTK 指令改寫 hook 衝突。
 *
 * ponytail: yagni: 不做 deny、不做 session state | upgrade if: 確認要把
 *           破壞性指令從「告警」升級為「阻擋」時，再加 permissionDecision 輸出
 */

const fs = require('fs');
const { classifyDestructiveCommand } = require('./ecc-lib/destructive-command');

const ZSH_MODIFIER_TRAP_RE = /(?<![\\{])\$([A-Za-z_][A-Za-z0-9_]*):([ehrualtAPQs])/g;
const MAX_ZSH_TRAP_HINTS = 3;

function commandFromStdin() {
  let raw = '';
  try {
    raw = fs.readFileSync(0, 'utf8');
  } catch {
    return { command: '', tool: '' };
  }
  if (!raw.trim()) return { command: '', tool: '' };
  try {
    const input = JSON.parse(raw);
    const ti = input.tool_input || {};
    return { command: ti.command || '', tool: input.tool_name || 'Bash' };
  } catch {
    return { command: '', tool: '' };
  }
}

function report(command, findings) {
  const line = '━'.repeat(52);
  process.stderr.write(`${line}\n`);
  process.stderr.write('[destructive-check] 偵測到破壞性指令\n');
  process.stderr.write(`${line}\n\n`);
  process.stderr.write(`  指令：${command}\n\n`);
  process.stderr.write(`  命中規則：${findings.join(', ')}\n\n`);
  process.stderr.write('  執行前請確認：\n');
  process.stderr.write('    1. 這個指令會改動或刪除哪些檔案／資料？\n');
  process.stderr.write('    2. 回滾方式是什麼？\n\n');
  process.stderr.write(`${line}\n`);
}

// ponytail: yagni: 僅做逐行字元掃描移除單引號字串與 heredoc 內文（不引入完整 shell AST）| upgrade if: 實測出現高誤報需語法樹分析時再替換
function stripSingleQuotesAndHeredocs(command) {
  const lines = String(command || '').split(/\r?\n/);
  const out = [];
  let inSingle = false;
  let inDouble = false;
  const pendingHeredocs = [];

  for (let li = 0; li < lines.length; li += 1) {
    const line = lines[li];

    if (pendingHeredocs.length > 0) {
      const current = pendingHeredocs[0];
      const candidate = current.stripTabs ? line.replace(/^\t+/, '') : line;
      if (candidate === current.delimiter) {
        pendingHeredocs.shift();
      }
      continue;
    }

    let buf = '';
    for (let i = 0; i < line.length; i += 1) {
      const ch = line[i];

      if (inSingle) {
        if (ch === "'") {
          inSingle = false;
          buf += "'";
        }
        continue;
      }

      if (inDouble) {
        if (ch === '\\' && i + 1 < line.length) {
          buf += ch + line[i + 1];
          i += 1;
          continue;
        }
        if (ch === '"') {
          inDouble = false;
        }
        buf += ch;
        continue;
      }

      if (ch === '\\' && i + 1 < line.length) {
        buf += ch + line[i + 1];
        i += 1;
        continue;
      }

      if (ch === "'") {
        inSingle = true;
        buf += "'";
        continue;
      }

      if (ch === '"') {
        inDouble = true;
        buf += '"';
        continue;
      }

      if (ch === '#' && (i === 0 || /[\s;&|()]/.test(line[i - 1]))) {
        buf += line.slice(i);
        break;
      }

      if (ch === '<' && line[i + 1] === '<') {
        if (line[i + 2] === '<') {
          buf += '<<<';
          i += 2;
          continue;
        }
        if (!line.slice(0, i).includes('((')) {
          const rest = line.slice(i + 2);
          const m = rest.match(/^(-?)[ \t]*(?:'([^']+)'|"([^"]+)"|([A-Za-z_][A-Za-z0-9_]*))/);
          if (m) {
            const stripTabs = m[1] === '-';
            const delimiter = m[2] || m[3] || m[4];
            pendingHeredocs.push({ delimiter, stripTabs });
            buf += `<<${m[0]}`;
            i += 1 + m[0].length;
            continue;
          }
        }
      }

      buf += ch;
    }

    out.push(buf);
  }

  return out.join('\n');
}

function findZshModifierTraps(command) {
  const cleaned = stripSingleQuotesAndHeredocs(command);
  const hits = [];
  const seen = new Set();
  ZSH_MODIFIER_TRAP_RE.lastIndex = 0;
  let match;
  while ((match = ZSH_MODIFIER_TRAP_RE.exec(cleaned)) !== null) {
    const key = `$${match[1]}:${match[2]}`;
    if (seen.has(key)) continue;
    seen.add(key);
    hits.push({ name: match[1], mod: match[2] });
    if (hits.length >= MAX_ZSH_TRAP_HINTS) break;
  }
  return hits;
}

function formatZshModifierHint(hits) {
  if (hits.length === 1) {
    const { name, mod } = hits[0];
    return `⚠️ zsh 修飾符陷阱：\`$${name}:${mod}\` 在 zsh 會被當成修飾符 \`:${mod}\` 展開。請改寫成 \`\${${name}}:...\`。詳見 docs/zsh-known-issues.md 陷阱一。`;
  }
  const vars = hits.map(h => `\`$${h.name}:${h.mod}\``).join('、');
  const mods = hits.map(h => `\`:${h.mod}\``).join('、');
  const fixes = hits.map(h => `\`\${${h.name}}:...\``).join('、');
  return `⚠️ zsh 修飾符陷阱：${vars} 在 zsh 會被當成修飾符 ${mods} 展開。請改寫成 ${fixes}。詳見 docs/zsh-known-issues.md 陷阱一。`;
}

function reportZshModifierHint(hits) {
  const payload = {
    hookSpecificOutput: {
      hookEventName: 'PreToolUse',
      additionalContext: formatZshModifierHint(hits),
    },
  };
  process.stdout.write(`${JSON.stringify(payload)}\n`);
}

function main() {
  const args = process.argv.slice(2);
  let command;
  let tool = 'Bash';

  if (args.length > 0) {
    command = args.join(' ');
  } else {
    const fromStdin = commandFromStdin();
    command = fromStdin.command;
    tool = fromStdin.tool || 'Bash';
  }

  if (!command) return 0;

  const findings = classifyDestructiveCommand(tool, command);
  if (findings.length > 0) {
    report(command, findings);
    return 1;
  }

  if (tool === 'Bash') {
    const zshHits = findZshModifierTraps(command);
    if (zshHits.length > 0) {
      reportZshModifierHint(zshHits);
    }
  }

  return 0;
}

if (require.main === module) {
  try {
    process.exit(main());
  } catch (err) {
    // fail-open（T-010）：exit 2 會阻擋工具呼叫，本腳本自身故障不該有這種殺傷力
    process.stderr.write(`[destructive-check] 執行錯誤（已略過檢查）：${err.message}\n`);
    process.exit(0);
  }
}

module.exports = { main, stripSingleQuotesAndHeredocs, findZshModifierTraps, formatZshModifierHint };

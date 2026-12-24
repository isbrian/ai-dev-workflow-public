#!/usr/bin/env python3
"""掃 HTML/CSS 抓「AI 生成感」與中文排版問題。

官方 frontend-design skill 列出了 AI 設計的破綻，但那是給人讀的散文；
本工具把可機械判定的部分變成檢查。另加官方完全沒有的中文排版規則
——它的建議（line length < 80 characters、serif 加大 line-height）
是英文導向，直接套用到中文會出錯。

用法:
    python3 check-ui-slop.py page.html [more.html ...]
    python3 check-ui-slop.py --strict page.html   # WARN 也視為失敗

退出碼: 0 = 通過, 1 = 有 ERROR（--strict 時 WARN 也算）

ponytail: stdlib: re + argparse | upgrade if: 需要真正的 CSS AST，改用 tinycss2
"""
import argparse
import pathlib
import re
import sys

findings = []


def add(level, where, msg, fix):
    findings.append((level, where, msg, fix))


# ── 官方 frontend-design 點名的配色 tell ──────────────────
TELL_COLORS = {
    "#f4f1ea": "暖奶油背景——AI 生成的預設色，一眼可辨",
    "#d97757": "terracotta 強調色——這是 Claude 自己的介面色，在使用者的設計裡是明顯破綻",
    "#0b0b0b": "偏色近黑——用純黑或明確的深色，不要這種「假黑」",
    "#111111": "偏色近黑——用純黑或明確的深色，不要這種「假黑」",
}


def check_colors(text, where):
    lowered = text.lower()
    for hex_code, why in TELL_COLORS.items():
        short = hex_code[:4] if len(hex_code) == 7 and hex_code[1] == hex_code[2] else None
        if hex_code in lowered:
            add("WARN", where, f"使用了 {hex_code}：{why}",
                "換成與主題相符、非預設的色值")
        elif short and re.search(rf"{re.escape(short)}\b", lowered):
            add("WARN", where, f"使用了 {short}（等同 {hex_code}）：{why}",
                "換成與主題相符、非預設的色值")


def check_saas_card_kit(text, where):
    """所有元素同一個圓角、同一個灰陰影——官方點名的 SaaS-card kit。"""
    radii = re.findall(r"border-radius\s*:\s*([^;}\n]+)", text, re.I)
    norm = [r.strip().lower() for r in radii if "0" != r.strip()]
    uniq = set(norm)
    if len(norm) >= 5 and len(uniq) == 1:
        add("WARN", where,
            f"全站只用單一圓角值 {norm[0]}（出現 {len(norm)} 次）——"
            "不分層級一律同圓角是 AI slop 特徵",
            "依元素層級區分圓角，或改用直角搭配其他區隔手法")

    shadows = re.findall(r"box-shadow\s*:\s*([^;}\n]+)", text, re.I)
    generic = [s for s in shadows
               if re.search(r"rgba\(\s*0\s*,\s*0\s*,\s*0\s*,\s*0?\.(0[5-9]|1\d?)\s*\)", s, re.I)]
    if len(generic) >= 3:
        add("WARN", where,
            f"重複使用通用灰陰影 rgba(0,0,0,.1) 類 {len(generic)} 次",
            "陰影應服務層級關係；同一個軟灰陰影套用到所有卡片是預設感來源")


def check_template_chrome(text, where):
    """全大寫 eyebrow、middle dot 串接、箭頭後綴。"""
    if re.search(r"text-transform\s*:\s*uppercase", text, re.I):
        if re.search(r"letter-spacing\s*:\s*0?\.\d+e?m", text, re.I):
            add("WARN", where,
                "全大寫 + 字距放寬的 eyebrow 標籤——官方點名的模板感套路",
                "改用一般大小寫；標籤要編碼資訊而非裝飾")

    # 'A · B · C' 串接（排除單純的分隔線用法）
    if len(re.findall(r"[^\s>]\s*·\s*[^\s<]", text)) >= 3:
        add("WARN", where, "多處使用 'A · B · C' 中間點串接 meta 資訊",
            "改用語意結構（definition list / 分欄），不要靠中間點串字串")

    # 按鈕/連結文字尾端的 →
    if re.search(r"→\s*<\s*/\s*(a|button)\s*>", text, re.I):
        add("WARN", where, "連結或按鈕文字尾端加了 → 箭頭",
            "官方點名的 tell；動詞本身就該說清楚去向")


def check_motion(text, where):
    """每區塊都 fade-and-slide-up 進場。"""
    keyframes = re.findall(r"@keyframes\s+([\w-]+)", text, re.I)
    fade_like = [k for k in keyframes
                 if re.search(r"fade|slide|reveal|appear", k, re.I)]
    if fade_like and len(re.findall(r"animation\s*:", text, re.I)) >= 4:
        add("WARN", where,
            f"大量進場動畫（{fade_like}）——每個區塊都 fade-and-slide-up 是 AI 生成的預設",
            "留一次有編排的進場即可；其餘動效應回應使用者操作")

    if not re.search(r"prefers-reduced-motion", text, re.I) and keyframes:
        add("ERROR", where, "有動畫但未處理 prefers-reduced-motion",
            "加 @media (prefers-reduced-motion: reduce) 關閉非必要動效——這是無障礙硬要求")


def check_fonts(text, where):
    if re.search(r"font-family[^;}\n]*\bInter\b", text, re.I):
        add("WARN", where, "使用 Inter——官方 web-artifacts-builder 明確點名的 AI slop 字體",
            "選一個符合該設計主題的字體")

    # 中文字體缺 fallback：PPT 不能 fallback，但 HTML 可以，不用白不用
    for m in re.finditer(r"font-family\s*:\s*([^;}\n]+)", text, re.I):
        stack = m.group(1)
        if re.search(r"PingFang|Heiti|Noto Sans (TC|SC)|JhengHei", stack, re.I):
            if "," not in stack:
                add("ERROR", where,
                    f"中文字體 {stack.strip()} 沒有 fallback 清單",
                    '寫成 "PingFang TC","Noto Sans TC","Microsoft JhengHei",sans-serif')


# ── 中文排版：官方 frontend-design 完全沒有涵蓋 ──────────
CJK = re.compile(r"[一-鿿]")


HEADING_SEL = re.compile(r"h[1-6]\b|title|heading|kicker|label|bar-name|\.num",
                         re.I)


def _cjk_ratio(text):
    """粗略的中文密度。用以區分純中文頁與中英混排的技術文件——
    兩者的舒適行長差很多，套同一組閾值會大量誤報。"""
    body = re.sub(r"<(script|style)[^>]*>.*?</\1>", " ", text,
                  flags=re.S | re.I)
    body = re.sub(r"<[^>]+>", " ", body)
    cjk = len(CJK.findall(body))
    latin = len(re.findall(r"[A-Za-z]", body))
    total = cjk + latin
    return (cjk / total) if total else 0.0


def _selector_before(text, pos):
    """取得宣告所屬的選擇器：本規則塊的 { 往前，到上一個 } 或 { 為止。"""
    head = text[:pos]
    brace = head.rfind("{")
    if brace < 0:
        return ""
    prev = max(head.rfind("}", 0, brace), head.rfind("{", 0, brace))
    sel = head[prev + 1:brace]
    # 第一條規則前面沒有 } 可依靠，會把 <style> 之前的 HTML 一起吃進來
    sel = re.sub(r"<[^>]*>", " ", sel)
    sel = re.sub(r"\s+", " ", sel).strip()
    return sel or "body"


def _is_display_type(text, pos):
    """同規則塊字級是否屬於標題／數字標記。

    比選擇器名稱比對通用——命名千奇百怪（.step-n、.kpi、.stat），
    但「字大」這個特徵一致，而大字本來就該收緊行高。
    """
    head = text[:pos]
    brace = head.rfind("{")
    end = text.find("}", pos)
    if brace < 0 or end < 0:
        return False
    block = text[brace + 1:end]
    for m in re.finditer(r"font-size\s*:\s*([\d.]+)(px|rem|em)", block, re.I):
        v, unit = float(m.group(1)), m.group(2).lower()
        if (unit == "px" and v >= 20) or (unit in ("rem", "em") and v >= 1.3):
            return True
    return False


def check_cjk_typography(text, where):
    ratio = _cjk_ratio(text)
    if ratio < 0.25:
        return  # 中文佔比太低，中文排版規則不適用

    # 行高：只看內文，標題本來就該收緊，不可一律要求 1.7
    for m in re.finditer(r"line-height\s*:\s*([\d.]+)\s*[;}\n]", text, re.I):
        sel = _selector_before(text, m.start())
        if HEADING_SEL.search(sel) or _is_display_type(text, m.start()):
            continue
        try:
            v = float(m.group(1))
        except ValueError:
            continue
        if v < 1.5:
            add("WARN", where,
                f"內文 line-height: {v} 偏小（選擇器 '{sel.strip()[:40]}'）",
                "中文字面率高於拉丁字母，內文建議 1.7~1.8，不要沿用英文的 1.4")

    # 行長：官方的 80 characters 是英文標準。純中文頁遠低於此；
    # 中英混排的技術文件因夾帶大量英文詞，可適度放寬。
    limit_ch, limit_em = (48, 36) if ratio >= 0.7 else (72, 52)
    for m in re.finditer(r"max-width\s*:\s*(\d+)(ch|em|rem)", text, re.I):
        v, unit = int(m.group(1)), m.group(2).lower()
        over = (unit == "ch" and v > limit_ch) or (
            unit in ("em", "rem") and v > limit_em)
        if over:
            kind = "純中文" if ratio >= 0.7 else "中英混排"
            add("WARN", where,
                f"內文 max-width: {v}{unit} 偏寬"
                f"（中文密度 {ratio:.0%}，{kind}；官方 80 characters 是英文標準）",
                f"建議上限約 {limit_ch}ch / {limit_em}em")

    # 中英混排需要留間隙
    if not re.search(r"text-spacing|letter-spacing|word-spacing", text, re.I):
        if re.search(r"[一-鿿][A-Za-z0-9]|[A-Za-z0-9][一-鿿]", text):
            add("WARN", where,
                "中英/中數混排但未設定間距處理",
                "中西文之間應有約 0.25em 空隙，可用 text-autospace 或手動插入 <span>")


def scan(path, strict):
    text = pathlib.Path(path).read_text(encoding="utf-8", errors="ignore")
    where = pathlib.Path(path).name
    for fn in (check_colors, check_saas_card_kit, check_template_chrome,
               check_motion, check_fonts, check_cjk_typography):
        fn(text, where)


def main():
    ap = argparse.ArgumentParser(
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("files", nargs="+")
    ap.add_argument("--strict", action="store_true",
                    help="WARN 也視為失敗")
    args = ap.parse_args()

    for f in args.files:
        if not pathlib.Path(f).exists():
            sys.exit(f"找不到檔案: {f}")
        scan(f, args.strict)

    errors = [x for x in findings if x[0] == "ERROR"]
    warns = [x for x in findings if x[0] == "WARN"]
    for level, where, msg, fix in errors + warns:
        print(f"{'✗' if level == 'ERROR' else '!'} [{level}] {where}\n"
              f"    {msg}\n    → {fix}")
    if not findings:
        print("✓ 未偵測到 AI 生成感特徵與中文排版問題")
    print(f"\nERROR={len(errors)}  WARN={len(warns)}")

    # 這些是啟發式規則，不是真理。有意為之的設計可以無視 WARN。
    if errors or (args.strict and warns):
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())

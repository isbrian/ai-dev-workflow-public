#!/usr/bin/env python3
"""驗證 .pptx 的視覺缺陷——補 validate.py 抓不到的部分。

官方 pptx skill 的 validate.py 只驗 OOXML schema，四次回報 PASSED 的檔案
仍可能有扭曲數據的缺陷。本工具檢查 2026-09-22 實測踩到的 4 類問題，
外加官方 SKILL.md 點名會「損毀檔案」的 stacked + outEnd 組合。

用法:
    python3 verify-deck.py deck.pptx [--font-allow "Heiti TC,Menlo"]

退出碼: 0 = 全數通過, 1 = 有 ERROR, 0 = 僅 WARN（不阻斷）

ponytail: stdlib: zipfile + ElementTree 直接解析 OOXML
          | upgrade if: 需要修改檔案而非只讀，改用 python-pptx
"""
import argparse
import sys
import zipfile
from xml.etree import ElementTree as ET

NS = {
    "c": "http://schemas.openxmlformats.org/drawingml/2006/chart",
    "a": "http://schemas.openxmlformats.org/drawingml/2006/main",
    "p": "http://schemas.openxmlformats.org/presentationml/2006/main",
}
EMU_PER_INCH = 914400
# PingFang TC 在 fontconfig 環境解析不到，轉檔時中文渲染為空白方框。
FONT_DENY = {"PingFang TC", "PingFang SC", "PingFang HK"}

findings = []


def add(level, slide, msg, fix):
    findings.append((level, slide, msg, fix))


def _keeps_decimals(format_code):
    """formatCode 是否保留小數位。

    pptxgenjs 的預設是 '#,##0'——有 numFmt 節點，但零小數位，
    所以「檢查 numFmt 是否存在」抓不到問題，必須看 formatCode 內容。
    'General' 顯示原值不截斷，視為安全。
    """
    if not format_code:
        return False
    if format_code.strip().lower() == "general":
        return True
    tail = format_code.split(".", 1)
    return len(tail) > 1 and ("0" in tail[1] or "#" in tail[1])


def check_charts(z):
    """圖表：資料標籤格式 vs 實際數值 + stacked/outEnd 致命組合。"""
    for name in [n for n in z.namelist() if n.startswith("ppt/charts/chart")]:
        root = ET.fromstring(z.read(name))
        for plot in root.iter():
            if not plot.tag.split("}")[-1].endswith("Chart"):
                continue
            grouping = plot.find("c:grouping", NS)
            stacked = grouping is not None and grouping.get("val") in (
                "stacked", "percentStacked")
            # plot 層級的 dLbls 是各 series 的預設值
            plot_dlbls = plot.find("c:dLbls", NS)

            for ser in plot.findall("c:ser", NS):
                ser_dlbls = ser.find("c:dLbls", NS)
                dlbls = ser_dlbls if ser_dlbls is not None else plot_dlbls
                if dlbls is None:
                    continue
                show = dlbls.find("c:showVal", NS)
                if show is None or show.get("val") not in ("1", "true"):
                    continue

                # 實際數值是否含小數
                values = []
                for pt in ser.findall(".//c:val//c:pt/c:v", NS):
                    try:
                        values.append(float(pt.text))
                    except (TypeError, ValueError):
                        pass
                has_decimals = any(v != int(v) for v in values)

                numfmt = dlbls.find("c:numFmt", NS)
                code = numfmt.get("formatCode") if numfmt is not None else None
                # 缺陷 1：資料有小數但格式不保留 → 4.80 顯示為 5，扭曲數據
                if has_decimals and not _keeps_decimals(code):
                    sample = next(v for v in values if v != int(v))
                    add(
                        "ERROR", name,
                        f"資料含小數（如 {sample}）但資料標籤格式為 "
                        f"'{code or '未指定'}'，會四捨五入顯示為 {round(sample)}，扭曲數據",
                        'pptxgenjs 設 dataLabelFormatCode: "0.00"'
                        "（預設 #,##0 是零小數位）",
                    )

                pos = dlbls.find("c:dLblPos", NS)
                # 官方 SKILL.md：stacked 用 outEnd 會損毀檔案
                if stacked and pos is not None and pos.get("val") == "outEnd":
                    add(
                        "ERROR", name,
                        "stacked 圖表的 dataLabelPosition 為 outEnd —— PowerPoint 會判定檔案損毀",
                        "改用 ctr / inEnd / inBase",
                    )


def check_slides(z, font_allow):
    """逐張投影片：表格欄寬溢出 + 字體黑名單。"""
    slides = sorted(n for n in z.namelist()
                    if n.startswith("ppt/slides/slide") and n.endswith(".xml"))
    for name in slides:
        root = ET.fromstring(z.read(name))

        # 缺陷 3：表格 colW 總和 > 表格框寬 → 最右欄被切掉。
        # 這是 python-pptx 邊界檢查的盲區：表格 shape 本身在畫布內。
        for frame in root.iter(f"{{{NS['p']}}}graphicFrame"):
            ext = frame.find(".//p:xfrm/a:ext", NS)
            tbl = frame.find(".//a:tbl", NS)
            if ext is None or tbl is None:
                continue
            frame_w = int(ext.get("cx", 0))
            cols = [int(gc.get("w", 0))
                    for gc in tbl.findall(".//a:tblGrid/a:gridCol", NS)]
            total = sum(cols)
            if frame_w and total > frame_w + 9144:  # 容許 0.01 吋誤差
                over = (total - frame_w) / EMU_PER_INCH
                add(
                    "ERROR", name,
                    f"表格欄寬總和 {total/EMU_PER_INCH:.2f}\" 超出框寬 "
                    f"{frame_w/EMU_PER_INCH:.2f}\"（溢出 {over:.2f}\"），最右欄會被切掉",
                    "重新分配 colW 使總和等於可用寬度，並加 console.assert 防回歸",
                )

        # 字體黑名單
        used = {el.get("typeface") for el in root.iter()
                if el.get("typeface")}
        for f in sorted(used & FONT_DENY):
            add("ERROR", name,
                f"使用了 {f} —— fontconfig 解析不到，轉檔時中文會渲染成空白方框",
                "改用 Heiti TC（macOS 內建正體黑體）")
        if font_allow:
            for f in sorted(used - set(font_allow) - FONT_DENY):
                add("WARN", name, f"字體 {f} 不在允許清單內", "確認目標平台有此字體")


def check_bounds(path):
    """元素是否超出畫布。需要 python-pptx，缺少時跳過而非失敗。"""
    try:
        from pptx import Presentation
    except ImportError:
        add("WARN", "-", "未安裝 python-pptx，略過邊界檢查",
            "uv pip install python-pptx")
        return
    prs = Presentation(path)
    sw, sh = prs.slide_width, prs.slide_height
    for i, slide in enumerate(prs.slides, 1):
        for shape in slide.shapes:
            if None in (shape.left, shape.top, shape.width, shape.height):
                continue
            right, bottom = shape.left + shape.width, shape.top + shape.height
            if shape.left < 0 or shape.top < 0 or right > sw + 9144 or bottom > sh + 9144:
                add("ERROR", f"slide{i}",
                    f"元素 '{(shape.name or '?')[:30]}' 超出畫布 "
                    f"(right={right/EMU_PER_INCH:.2f}\" bottom={bottom/EMU_PER_INCH:.2f}\")",
                    "座標超出不會被裁切，元素會直接消失——修正 x/y/w/h")


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("pptx")
    ap.add_argument("--font-allow", default="",
                    help="逗號分隔的允許字體清單，留空則不檢查")
    args = ap.parse_args()

    allow = [f.strip() for f in args.font_allow.split(",") if f.strip()]
    with zipfile.ZipFile(args.pptx) as z:
        check_charts(z)
        check_slides(z, allow)
    check_bounds(args.pptx)

    errors = [f for f in findings if f[0] == "ERROR"]
    warns = [f for f in findings if f[0] == "WARN"]

    for level, where, msg, fix in errors + warns:
        mark = "✗" if level == "ERROR" else "!"
        print(f"{mark} [{level}] {where}\n    {msg}\n    → {fix}")

    if not findings:
        print("✓ 視覺缺陷檢查全數通過")
    print(f"\nERROR={len(errors)}  WARN={len(warns)}")
    # 注意：validate.py 通過不代表這裡會通過，兩者互補，都要跑。
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())

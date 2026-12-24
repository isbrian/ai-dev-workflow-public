#!/usr/bin/env python3
"""把 .pptx 轉成逐頁 PNG 供視覺 QA。

schema 驗證與本檔的姊妹工具 verify-deck.py 都只看檔案結構，
最終仍須用眼睛看渲染結果。本工具產出兩種互補的圖：

  LibreOffice → 版面結構（位置/重疊/圖表數值）。中文會顯示為方框，
                這是 LibreOffice 自身的字體快取限制，不代表檔案有問題。
  qlmanage    → macOS 原生渲染，中文字體正確，但只出第一頁。

用法:
    python3 render-preview.py deck.pptx [-o /tmp/preview] [--dpi 130]

ponytail: dep: 官方 pptx skill 的 run_soffice + PyMuPDF
          | upgrade if: 需要 Windows/Linux 支援，qlmanage 段要換掉
"""
import argparse
import pathlib
import shutil
import subprocess
import sys

SOFFICE_SCRIPTS = (
    pathlib.Path.home()
    / ".claude/plugins/marketplaces/anthropic-agent-skills/skills/pptx/scripts"
)


def to_pdf(src, outdir):
    """用官方 wrapper 轉 PDF——直接呼叫 soffice 在沙箱會 hang。"""
    if not SOFFICE_SCRIPTS.exists():
        print(f"! 找不到官方 pptx skill: {SOFFICE_SCRIPTS}", file=sys.stderr)
        print("  claude plugin install document-skills@anthropic-agent-skills",
              file=sys.stderr)
        return None
    if not shutil.which("soffice"):
        print("! 未安裝 LibreOffice，略過版面預覽", file=sys.stderr)
        print("  brew install --cask libreoffice", file=sys.stderr)
        return None

    sys.path.insert(0, str(SOFFICE_SCRIPTS))
    from office.soffice import run_soffice  # noqa: E402

    r = run_soffice(
        ["--headless", "--convert-to", "pdf", "--outdir", str(outdir), str(src)],
        capture_output=True, text=True, timeout=300,
    )
    pdf = outdir / (src.stem + ".pdf")
    if r.returncode != 0 or not pdf.exists():
        print(f"! 轉 PDF 失敗 (rc={r.returncode})", file=sys.stderr)
        print((r.stderr or "")[-300:], file=sys.stderr)
        return None
    return pdf


def pdf_to_png(pdf, outdir, dpi):
    try:
        import pymupdf
    except ImportError:
        print("! 未安裝 pymupdf，略過 PNG 轉換", file=sys.stderr)
        print("  uv pip install pymupdf", file=sys.stderr)
        return []
    doc = pymupdf.open(pdf)
    out = []
    for i, page in enumerate(doc, 1):
        p = outdir / f"slide{i}.png"
        page.get_pixmap(dpi=dpi).save(p)
        out.append(p)
    return out


def native_cover(src, outdir):
    """macOS Quick Look：驗證中文字體是否真的渲染得出來。"""
    if not shutil.which("qlmanage"):
        return None
    ql = outdir / "native"
    ql.mkdir(exist_ok=True)
    subprocess.run(
        ["qlmanage", "-t", "-s", "2400", "-o", str(ql), str(src)],
        capture_output=True, timeout=120,
    )
    shots = list(ql.glob("*.png"))
    return shots[0] if shots else None


def main():
    ap = argparse.ArgumentParser(
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("pptx")
    ap.add_argument("-o", "--outdir", default="/tmp/deck-preview")
    ap.add_argument("--dpi", type=int, default=130)
    args = ap.parse_args()

    src = pathlib.Path(args.pptx).resolve()
    if not src.exists():
        sys.exit(f"找不到檔案: {src}")
    outdir = pathlib.Path(args.outdir)
    outdir.mkdir(parents=True, exist_ok=True)
    for old in outdir.glob("*.pdf"):
        old.unlink()

    pngs = []
    pdf = to_pdf(src, outdir)
    if pdf:
        pngs = pdf_to_png(pdf, outdir, args.dpi)
        for p in pngs:
            print(f"  版面  {p}")

    cover = native_cover(src, outdir)
    if cover:
        print(f"  字體  {cover}  ← 中文應正常顯示；若此圖正常而版面圖是方框，")
        print("        表示檔案沒問題，是 LibreOffice 的字體快取限制")

    if not pngs and not cover:
        sys.exit("沒有產出任何預覽圖")
    print(f"\n共 {len(pngs)} 頁版面圖" + ("，含 1 張原生封面" if cover else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main())

/**
 * PPT 生成骨架——複製後改內容即可，正確做法已內建。
 *
 * 已避開的坑（都是 validate.py 抓不到的）：
 *   1. dataLabelFormatCode  未設會把 4.80 顯示為 5（預設 #,##0 零小數位）
 *   2. barDir:"bar" 順序     由下往上排，需反轉輸入
 *   3. 表格 colW 總和        超出不縮放，最右欄被切掉
 *   4. 分隔線                極細填充矩形會被加粗加深，用原生 line shape
 *
 * 用法——這是「複製用的範本」，不可原地執行
 * （node 從腳本所在目錄往上找 node_modules，不是從 cwd）：
 *
 *   SK=~/.claude/skills/document-generation/scripts
 *   cp "$SK/deck-skeleton.js" ./build-deck.js   # 複製進你的專案
 *   npm install pptxgenjs
 *   node build-deck.js
 *   python3 "$SK/verify-deck.py" out.pptx --font-allow "Heiti TC,Menlo"
 *   python3 "$SK/render-preview.py" out.pptx
 */
const pptxgen = require("pptxgenjs");

// ── 主題：theme-factory / Modern Minimalist（只取配色，字體自行替換）──
const T = {
  charcoal: "36454F",
  slate: "708090",
  lightgray: "D3D3D3",
  white: "FFFFFF",
  paper: "F6F7F8",
  rule: "E4E7E9",
};
// ── 資料色：data-visualization skill 的色盲友善調色盤 ──
const D = { blue: "4C72B0", orange: "DD8452", green: "55A868", red: "C44E52" };

// Heiti TC：macOS 內建正體黑體。不要用 PingFang TC——fontconfig 解析不到，
// 轉檔時中文會整段渲染成空白方框。PPT 只存單一字體名，無 fallback 清單。
const FONT = "Heiti TC";
const MONO = "Menlo";

const pres = new pptxgen();
pres.layout = "LAYOUT_WIDE"; // 必須在 addSlide 前設定：13.33" × 7.5"

const M = 0.75;              // 邊距
const W = 13.33 - M * 2;     // 可用寬度 = 11.83"

/** 水平分隔線。不要用 h<0.02" 的 rect——渲染端會加粗加深。 */
function hrule(slide, y) {
  slide.addShape(pres.ShapeType.line, {
    x: M, y, w: W, h: 0, line: { color: T.rule, width: 1 },
  });
}

/** 頁眉：小標 + 主標 + 分隔線。 */
function head(slide, kicker, title) {
  slide.addText(kicker, {
    x: M, y: 0.42, w: W, h: 0.26, margin: 0,
    fontFace: FONT, fontSize: 11, color: T.slate, charSpacing: 0.6, // 不是 letterSpacing
  });
  slide.addText(title, {
    x: M, y: 0.72, w: W, h: 0.62, margin: 0,
    fontFace: FONT, fontSize: 28, bold: true, color: T.charcoal,
  });
  hrule(slide, 1.44);
}

/** 左側色條 + 說明文字。結構性元素用來編碼資訊（通過/淘汰），不作裝飾。 */
function callout(slide, y, h, color, text) {
  slide.addShape(pres.ShapeType.rect, {
    x: M, y, w: 0.045, h, fill: { color }, line: { width: 0 },
  });
  slide.addText(text, {
    x: M + 0.24, y, w: W - 0.24, h, margin: 0,
    fontFace: FONT, fontSize: 13, color: "4A5A66", lineSpacing: 22,
  });
}

/* ── 範例：原生圖表 ────────────────────────────────── */
{
  const s = pres.addSlide();
  head(s, "區塊標籤", "主標題");

  s.addChart(
    pres.ChartType.bar,
    [{
      name: "系列名",
      // barDir:"bar" 由下往上排，反轉輸入才能讓最高值顯示在最上面
      labels: ["D 最低", "C", "B", "A 最高"],
      values: [2.9, 3.4, 3.9, 4.8],
    }],
    {
      x: M, y: 2.05, w: W, h: 3.3,
      barDir: "bar",
      chartColors: [T.charcoal],
      showValue: true,
      dataLabelFormatCode: "0.00",   // ← 必填，否則 4.80 顯示為 5
      dataLabelPosition: "outEnd",   // 非 stacked 才可用；stacked 用會損毀檔案
      dataLabelFontFace: FONT,
      dataLabelColor: T.charcoal,
      showLegend: false,
      showTitle: false,              // 預設圖表很醜，這些要明確設定
      catAxisLabelFontFace: FONT,
      valAxisLabelFontFace: FONT,
      valAxisMaxVal: 5,
      valAxisMinVal: 0,
      valGridLine: { color: T.rule, size: 1 },
      catGridLine: { style: "none" },
    }
  );

  callout(s, 5.6, 0.85, D.green, "重點說明放這裡。");
}

/* ── 範例：表格 ────────────────────────────────────── */
{
  const s = pres.addSlide();
  head(s, "區塊標籤", "表格範例");

  // colW 總和必須等於 W，否則最右欄被切掉且不會有任何錯誤提示
  const colW = [3.23, 1.8, 1.6, 1.6, 1.6, 2.0];
  console.assert(
    Math.abs(colW.reduce((a, b) => a + b, 0) - W) < 0.01,
    `colW 總和 ${colW.reduce((a, b) => a + b, 0)} ≠ 可用寬度 ${W}`
  );

  const cell = (text, opts = {}) => ({
    text,
    // options 物件不可共用——pptxgenjs 會就地改寫成 EMU，每次都要新建
    options: {
      fontFace: FONT, fontSize: 13, valign: "middle",
      margin: [6, 6, 6, 8], ...opts,
    },
  });

  s.addTable(
    [
      ["項目", "欄一", "欄二", "欄三", "欄四", "合計"].map((t, i) =>
        cell(t, { bold: true, color: T.slate, fontSize: 12,
                  align: i === 0 ? "left" : "center",
                  fill: { color: T.paper } })),
      [
        cell("列標題", { bold: true }),
        cell("●", { align: "center", color: D.green }),
        cell("●", { align: "center", color: D.green }),
        cell("◐", { align: "center", color: D.orange }),
        cell("○", { align: "center", color: D.red }),
        cell("2 / 4", { align: "center", fontFace: MONO }),
      ],
    ],
    { x: M, y: 2.1, w: W, colW, rowH: 0.52,
      border: { type: "solid", color: T.rule, pt: 1 } }
  );
}

pres.writeFile({ fileName: "out.pptx" }).then((f) => {
  console.log("written:", f);
  console.log("接著必跑：verify-deck.py 與 render-preview.py");
});

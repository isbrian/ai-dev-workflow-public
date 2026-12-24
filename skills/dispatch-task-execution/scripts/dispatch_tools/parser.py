"""parser - Frontmatter parsing for dispatch files.

模組職責：
  - parse_frontmatter: 解析 markdown 開頭的 YAML frontmatter
      - 無 frontmatter → 回傳 {}
      - YAML 解析失敗 → ValueError（F6 設定錯誤）
      - PyYAML 未安裝 → RuntimeError

對應 SKILL.md §演算法規格 - 失敗語意（F6 設定錯誤）。
"""

import re
from pathlib import Path


def parse_frontmatter(file_path: Path) -> dict:
    """Parse YAML frontmatter from a markdown dispatch file.

    Returns empty dict if no frontmatter is present.
    Raises ValueError on YAML parse failure (F6 setting error).
    Raises RuntimeError if PyYAML is not installed.
    """
    try:
        import yaml
    except ImportError:
        raise RuntimeError(
            "PyYAML is required for frontmatter parsing. "
            "Install with: pip install pyyaml"
        )

    content = file_path.read_text(encoding="utf-8")
    # Match --- ... --- at start of file (DOTALL allows multi-line)
    match = re.match(r"^---\s*\n(.*?)\n---\s*\n", content, re.DOTALL)
    if not match:
        return {}

    try:
        result = yaml.safe_load(match.group(1))
        return result if isinstance(result, dict) else {}
    except yaml.YAMLError as e:
        raise ValueError(
            f"Failed to parse frontmatter in {file_path}: {e}"
        )

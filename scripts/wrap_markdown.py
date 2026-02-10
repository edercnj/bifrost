#!/usr/bin/env python3
"""
Wrap long prose lines in markdown files to comply with MD013 (80 chars).

Preserves:
- Tables (lines starting with |)
- Code blocks (``` fenced blocks)
- YAML frontmatter (--- delimited)
- Headings (lines starting with #)
- Mermaid diagrams and other code blocks
- List indentation
- Blockquote prefixes (>)
- Blank lines
"""

import re
import sys
import textwrap


def is_table_line(line: str) -> bool:
    stripped = line.strip()
    return stripped.startswith("|") and stripped.endswith("|")


def is_heading(line: str) -> bool:
    return line.lstrip().startswith("#")


def is_hr(line: str) -> bool:
    stripped = line.strip()
    return stripped in ("---", "***", "___") and not stripped == "---"


def get_indent(line: str) -> str:
    """Get leading whitespace of a line."""
    return line[: len(line) - len(line.lstrip())]


def wrap_prose_line(line: str, max_len: int = 80) -> list[str]:
    """Wrap a single prose line, preserving leading indent and blockquote."""
    if len(line) <= max_len:
        return [line]

    # Detect blockquote prefix
    bq_match = re.match(r"^(\s*>\s*)", line)
    if bq_match:
        prefix = bq_match.group(1)
        rest = line[len(prefix) :]
        # For continuation lines use "> " prefix
        cont_prefix = re.sub(r"[^ >]", " ", prefix)
        # Make sure continuation has "> " pattern
        if ">" in prefix:
            cont_prefix = "> "
            if prefix.startswith("> "):
                cont_prefix = "> "

        wrapped = textwrap.fill(
            rest,
            width=max_len - len(cont_prefix),
            initial_indent="",
            subsequent_indent="",
            break_long_words=False,
            break_on_hyphens=False,
        )
        lines = wrapped.split("\n")
        result = [prefix + lines[0]]
        for l in lines[1:]:
            result.append(cont_prefix + l)
        return result

    # Detect list item (-, *, 1., etc.) with indentation
    list_match = re.match(r"^(\s*(?:[-*+]|\d+\.)\s+)", line)
    if list_match:
        prefix = list_match.group(1)
        rest = line[len(prefix) :]
        cont_indent = " " * len(prefix)
        wrapped = textwrap.fill(
            rest,
            width=max_len - len(cont_indent),
            initial_indent="",
            subsequent_indent="",
            break_long_words=False,
            break_on_hyphens=False,
        )
        lines = wrapped.split("\n")
        result = [prefix + lines[0]]
        for l in lines[1:]:
            result.append(cont_indent + l)
        return result

    # Detect numbered item continuation (indented text under a list)
    indent = get_indent(line)
    if indent:
        rest = line.lstrip()
        wrapped = textwrap.fill(
            rest,
            width=max_len - len(indent),
            initial_indent="",
            subsequent_indent="",
            break_long_words=False,
            break_on_hyphens=False,
        )
        lines = wrapped.split("\n")
        return [indent + l for l in lines]

    # Plain prose paragraph
    wrapped = textwrap.fill(
        line,
        width=max_len,
        break_long_words=False,
        break_on_hyphens=False,
    )
    return wrapped.split("\n")


def process_file(filepath: str, max_len: int = 80) -> bool:
    """Process a markdown file and wrap long lines. Returns True if modified."""
    with open(filepath, "r", encoding="utf-8") as f:
        lines = f.readlines()

    result = []
    in_code_block = False
    in_frontmatter = False
    frontmatter_count = 0
    modified = False

    for i, raw_line in enumerate(lines):
        line = raw_line.rstrip("\n")

        # Track YAML frontmatter
        if i == 0 and line.strip() == "---":
            in_frontmatter = True
            frontmatter_count = 1
            result.append(line)
            continue
        if in_frontmatter:
            if line.strip() == "---":
                frontmatter_count += 1
                if frontmatter_count >= 2:
                    in_frontmatter = False
            result.append(line)
            continue

        # Track code blocks
        if line.lstrip().startswith("```"):
            in_code_block = not in_code_block
            result.append(line)
            continue
        if in_code_block:
            result.append(line)
            continue

        # Skip tables
        if is_table_line(line):
            result.append(line)
            continue

        # Skip headings
        if is_heading(line):
            result.append(line)
            continue

        # Skip blank lines
        if not line.strip():
            result.append(line)
            continue

        # Skip lines that are already short enough
        if len(line) <= max_len:
            result.append(line)
            continue

        # Wrap long prose lines
        wrapped = wrap_prose_line(line, max_len)
        if len(wrapped) > 1 or wrapped[0] != line:
            modified = True
        result.extend(wrapped)

    if modified:
        with open(filepath, "w", encoding="utf-8") as f:
            f.write("\n".join(result))
            # Preserve final newline if original had one
            if lines and lines[-1].endswith("\n"):
                f.write("\n")

    return modified


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("Usage: wrap_markdown.py <file1.md> [file2.md ...]")
        sys.exit(1)

    total_modified = 0
    for fpath in sys.argv[1:]:
        try:
            if process_file(fpath):
                total_modified += 1
                print(f"  ✓ Wrapped: {fpath}")
            else:
                print(f"  · No change: {fpath}")
        except Exception as e:
            print(f"  ✗ Error: {fpath}: {e}")

    print(f"\nDone. Modified {total_modified}/{len(sys.argv)-1} files.")

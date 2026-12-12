"""The one-page findings memo, as Markdown (docs/findings_memo.md) and PDF (outputs/findings_memo.pdf).

The two-page brief tells the whole story with charts. The memo is the version for someone who has two minutes: the
bottom line, five findings with their numbers, and what they mean for anyone measuring or managing court delay. Every
number comes from data/mart/findings.json, so the memo changes when the data or the method does.

    python -I pipeline/memo.py
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

from reportlab.lib import colors
from reportlab.lib.enums import TA_LEFT
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import mm
from reportlab.platypus import ListFlowable, ListItem, Paragraph, SimpleDocTemplate, Spacer

sys.path.insert(0, str(Path(__file__).resolve().parent))
from common import MART, OUTPUTS, REPOSITORY, ROOT, SCOPE  # noqa: E402
from standardize import ANALYSIS_CUTOFF  # noqa: E402

TITLE = "Where Justice Gets Stuck: findings memo"


def lakh(n: float) -> str:
    return f"{n / 1e5:,.1f} lakh"


def content(f: dict) -> dict:
    """The memo's sentences, shared by the Markdown and the PDF. Plain text with **bold** marks."""
    slow = f["q10_slow"]
    return {
        "subtitle": (f"{f['total_rows']:,} cases filed in Indian district and subordinate courts, 2010-2018. "
                     f"Every case still undecided on {ANALYSIS_CUTOFF} counts as open."),
        "bottom_line": (
            f"Delay is about **{f['q2_ratio']:.1f} times worse** than the usual measure shows. Counting open cases, half of all "
            f"cases take more than **{f['q2_km_median']:,.0f} days** to close, not {f['q2_naive_median']:,.0f}, and "
            f"**{f['q2_open_5y']:.0%}** are still open after five years. Where a case is filed matters more than what it is: "
            f"with case type, year and the people involved held constant, the slowest and fastest states differ "
            f"**{f['q10_state_spread']:.1f}-fold**."),
        "findings": [
            ("The usual delay figure hides the slowest courts.",
             f"Bihar's closed cases took a median {f['q2_slowest_state_naive']:,.0f} days, which looks fast; counting its open "
             f"cases gives {f['q2_slowest_state_km']:,.0f}, the slowest of any state. Closed-case averages flatter courts that "
             f"leave their hard cases open."),
            ("Cases stall before trial starts.",
             f"{f['q1_pretrial_share']:.0%} of the {lakh(f['q1_stuck'])} cases that never closed were last listed for admission, "
             f"summons, notice or appearance: the steps that get parties into court. Criminal cases sit there more often than "
             f"civil ones ({f['q1_pretrial_share_criminal']:.0%} against {f['q1_pretrial_share_civil']:.0%})."),
            ("State differences are not explained by case mix.",
             f"A Cox model on {f['q10_rows'] / 1e5:,.0f} lakh cases puts closure rates at {slow[0]['ratio']:.2f} times a comparable "
             f"Maharashtra case in {slow[0]['state']} and {slow[1]['ratio']:.2f} in {slow[1]['state']}, against "
             f"{f['q10_fast']['ratio']:.2f} in {f['q10_fast']['state']}. States explain {f['q5_between_state_share']:.0%} of the "
             f"variation in district speed once case mix is adjusted for."),
            ("Cheque-bounce cases are a large block, and few end in a verdict.",
             f"Section 138 NI Act cases are {f['q3_ni_share_of_open']:.0%} of all open cases ({lakh(f['q3_ni_open'])}). Only "
             f"{f['q8_ni_merits']:.0%} end on the merits, while {f['q8_ni_settled_or_withdrawn']:.0%} are settled or withdrawn."),
            ("At 2016-18 rates the backlog does not clear.",
             f"Filings outran recorded disposals in {f['q7_never']} of {f['q7_states_in_ddl']} states. Even if filings stopped, the "
             f"2026 backlog equals {f['q7_national_years']:.1f} years of disposals nationally and "
             f"{f['q7_top'][0]['years']:.0f} in {f['q7_top'][0]['state']}."),
        ],
        "implications": [
            ("Measure delay with open cases counted.",
             "Report survival-based medians (Kaplan-Meier) next to, or instead of, the average age of disposed cases."),
            ("Look first at process: service of summons, notice and appearance.",
             f"Together those steps hold {f['q1_pretrial_share']:.0%} of never-closed cases, more than evidence "
             f"({f['q1_top_share']:.0%}), the largest single stage."),
            ("Compare states and districts only after adjusting for case mix,",
             "and fix the records first: " + f"{f['q5_flagged']} districts are left out because even bail matters appear "
             "never to close there, which points to missing closure records rather than slow courts."),
        ],
        "method": (
            f"Data: Development Data Lab eCourts extract (CC BY-NC-SA 4.0), loaded to Parquet and modelled with dbt on DuckDB, "
            f"orchestrated with Dagster. {f['dq_rules']} data-quality rules run as dbt tests on every build "
            f"({f['dq_failed']} find known, documented problems). These are associations, not causes, and describe 2010-2018, "
            f"not courts today."),
        "source": f"Full analysis, code and two-page brief: {REPOSITORY}",
    }


def markdown(c: dict) -> str:
    findings = "\n".join(f"{i}. **{head}** {body}" for i, (head, body) in enumerate(c["findings"], 1))
    implications = "\n".join(f"- **{head}** {body}" for head, body in c["implications"])
    return f"""# {TITLE}

_{c['subtitle']}_

**Bottom line.** {c['bottom_line']}

## Five findings

{findings}

## What this means for anyone measuring or managing court delay

{implications}

---

<sub>{c['method']} {c['source']}. Generated by `pipeline/memo.py` from `data/mart/findings.json`; PDF:
[outputs/findings_memo.pdf](../outputs/findings_memo.pdf).</sub>
"""


def bold(text: str) -> str:
    parts = text.split("**")
    return "".join(f"<b>{p}</b>" if i % 2 else p for i, p in enumerate(parts))


def pdf(c: dict, path: Path) -> None:
    ink, muted, accent = colors.HexColor("#1f2933"), colors.HexColor("#52606d"), colors.HexColor("#9b2c2c")
    st = {
        "title": ParagraphStyle("title", fontName="Helvetica-Bold", fontSize=17, leading=21, textColor=ink),
        "sub": ParagraphStyle("sub", fontName="Helvetica-Oblique", fontSize=9, leading=12, textColor=muted),
        "head": ParagraphStyle("head", fontName="Helvetica-Bold", fontSize=11, leading=14, textColor=accent, spaceBefore=6),
        "body": ParagraphStyle("body", fontName="Helvetica", fontSize=9.6, leading=13.2, textColor=ink, alignment=TA_LEFT),
        "small": ParagraphStyle("small", fontName="Helvetica", fontSize=7.6, leading=10, textColor=muted),
    }
    doc = SimpleDocTemplate(str(path), pagesize=A4, leftMargin=18 * mm, rightMargin=18 * mm, topMargin=16 * mm,
                            bottomMargin=14 * mm, title=TITLE, author="Ritik Yadav")
    findings = ListFlowable([ListItem(Paragraph(f"<b>{h}</b> {bold(b)}", st["body"]), leftIndent=12, bulletColor=accent)
                             for h, b in c["findings"]], bulletType="1", bulletFontSize=9.6, leftIndent=14, spaceBefore=2)
    implications = ListFlowable([ListItem(Paragraph(f"<b>{h}</b> {bold(b)}", st["body"]), leftIndent=12, bulletColor=accent)
                                 for h, b in c["implications"]], bulletType="bullet", start="•", leftIndent=14)
    story = [
        Paragraph(TITLE, st["title"]), Spacer(1, 3), Paragraph(c["subtitle"], st["sub"]), Spacer(1, 8),
        Paragraph("<b>Bottom line.</b> " + bold(c["bottom_line"]), st["body"]), Spacer(1, 4),
        Paragraph("Five findings", st["head"]), findings, Spacer(1, 2),
        Paragraph("What this means for anyone measuring or managing court delay", st["head"]), implications,
        Spacer(1, 10), Paragraph(c["method"] + " " + c["source"] + ".", st["small"]),
    ]
    doc.build(story)
    if doc.page > 1:
        raise SystemExit(f"the memo ran to {doc.page} pages; it must fit on one")


def run() -> None:
    f = json.loads((MART / "findings.json").read_text())["figures"]
    c = content(f)
    OUTPUTS.mkdir(parents=True, exist_ok=True)
    pdf(c, OUTPUTS / "findings_memo.pdf")
    if SCOPE == "full":
        (ROOT / "docs" / "findings_memo.md").write_text(markdown(c), encoding="utf8", newline="\n")
    print("wrote", OUTPUTS / "findings_memo.pdf", flush=True)


if __name__ == "__main__":
    run()

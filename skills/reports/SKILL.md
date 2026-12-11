---
name: reports
description: Panther rules for writing and storing reports, summaries, analyses and write-ups. Use when asked to write a report, summary, audit, analysis, status update, post-mortem or any document meant to be kept or shared.
---

# Reports

## Where and how they are named
- About a project: `<project>/docs/reports/YYYY-MM-DD-<topic>.md`.
- Not about a project: `~/development/reports/YYYY-MM-DD-<topic>.md`.
- Use Markdown unless the user asks for another format (PDF, Word, slides).

## Structure
```markdown
# <Title>

**Date:** YYYY-MM-DD · **Author:** <name> · **Project:** <project or "none">

## Summary
Three to five sentences: what was looked at, the main finding, the recommendation.

## Findings
Numbered findings, each with the evidence: numbers, file paths, links, screenshots.

## Recommendations
What to do, in priority order, each with its expected effect.

## Next steps
Who does what by when. Open questions go here too.
```

## Writing rules
- Lead with the conclusion; put detail after it.
- Every claim has its evidence or source. Mark anything unverified as unverified.
- Numbers carry units and dates. Tables for comparisons, charts for trends.
- No secrets, passwords or personal data of other people in reports.
- Keep earlier reports: write a new dated report instead of overwriting an old one.

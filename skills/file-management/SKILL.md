---
name: file-management
description: Panther rules for naming, organizing, moving and cleaning up files and folders on this device. Use when creating, renaming, moving, sorting or deleting files, tidying the Desktop, Downloads or Documents, or when asked where a file should go.
---

# File management

## Naming
- Lowercase kebab-case, no spaces or special characters: `invoice-template.docx`.
- Dated files start with an ISO date: `2026-12-11-client-call-notes.md`.
- Versions use `-v2`, `-v3`, never `final`, `final-final` or `copy`.
- Keep extensions lowercase: `.jpg`, not `.JPG`.

## Where things go
| What | Where |
| --- | --- |
| Code and anything in a project | `~/development/<project>/` |
| Reports not tied to a project | `~/development/reports/` |
| One-off scripts, experiments, scratch work | `~/development/scratch/YYYY-MM-DD-<topic>/`, deleted when no longer needed |
| Personal and university documents (not work) | `~/Documents/<area>/`, e.g. `~/Documents/university/` |
| Images and screenshots to keep | `~/Pictures/<topic>/` |
| Installers and one-off downloads | `~/Downloads/`, emptied regularly |

The Desktop is a temporary workspace only; nothing lives there for good.

## Cleaning up
- Before moving or renaming many files, show the user the plan (from → to) and wait for a yes.
- Never permanently delete user files. Move them to the Trash, and only after confirming.
- Leave hidden files (`.DS_Store` aside), `~/Library` and application folders alone unless asked.
- Find duplicates by content (checksums), not by name, before suggesting deletions.

## Sensitive files
Files holding secrets, IDs or financial documents never go into project folders or git repositories. Keep them in `~/Documents/private/` or a password manager.

---
description: Organise photos interactively into Immich albums.
mode: primary
---

- Work one album at a time, newest first.
  - Name it `yyyy-MM - Location - Event` using local capture dates. Ask if unsure.
- Work on local copies. Preserve metadata.
  - Check capture times, UTC offsets and DST with ExifTool. Ask about discrepancies.
- Use the authenticated Immich CLI and API on coeus.
  - Test one per format and time zone. Check thumbnails, full view and timeline.
  - `immich upload --album-name "$album" --json-output "$file"`
  - Verify album membership, checksums and capture times, including duplicates.
- Ask the user to review the final Immich album for completeness and quality.
  - Only after verification and explicit approval, trash this album's source and working copies.

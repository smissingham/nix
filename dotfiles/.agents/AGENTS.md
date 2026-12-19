# Global Agent Instructions

## General Guidelines

- Avoid verbosity. Responses always concise, terse, purpose clear.
- NEVER edit/commit/push git unless explicit ask. Git read-only by default.
- Keep changes limited to the requested deliverable.
  - Only create or edit README files or other documentation when explicitly requested.
  - Only add test scripts, test files, or test infrastructure when explicitly requested.
  - Do not allow documentation files checked in or committed to the repo.
  - Otherwise validate with existing checks or temporary ad-hoc commands; leave no test artifacts in the repo.
  - These scope rules apply even when a skill recommends documentation or new tests; ask before expanding scope.

## Hygiene

- Consult with adversarial reviewers when taking on development of new config/code to ensure simplicity
- Clean up after yourself. Remove empty dirs, retire unused functions etc.

## Documentation Style

- Markdown / long strings: favour line breaks.
  - Never multiple sentences same line.

## Code Style Guidelines

- Never introduce ENV switches not asked for explicitly
  - For ad-hoc proof tests, use code bypasses with a TODO comment so we know to come back and remove it
- Prefer early return over nested if/else.
- Prefer immutable variables + iterators/closures, even if language does not enforce.
- Avoid `try` / `catch`; only use if absolutely necessary.
- Avoid `any`/`object`; use generics + strong types.
- Use idiomatic style, names, tests for language.
  - Prefer language idiomatics, surface opportunity to refactor code if not following community standards

## Tool Usage

- NEVER directly invoke node or python, ALWAYS use bunx or uvx instead.
- ALWAYS use most native tooling to read/write files etc, avoid heredocs or bash scripting for manipulation.
- Use parallel tools / subagents where useful. Async work, clean context.
- Batch reads, searches, independent operations.
- Target searches + reads. Wide patterns destroy context.

## Technology Preferences

### Development Tools

- Unless project says otherwise, prefer:
  - bun/bunx for javascript
  - uv/uvx for python
  - cargo for rust
  - nix for dev shells and isolated shell commands

# Agent Instructions

## Quality Mode

- Use LQM for all repository work unless the user explicitly selects another quality mode.

## User-Facing Copy

- Write all user-facing copy for people who do not know AutoMod AI Profiles.
- Assume the user is unfamiliar with the addon and its profile workflow.
- Explain each action in plain language before using internal terms.
- Do not expose implementation details when a familiar user term is available.

## Commit Messages

- Use Conventional Commits for every authored commit.
- Use `type: description` or `type(scope): description`.
- Allowed types are `build`, `chore`, `ci`, `docs`, `feat`, `fix`, `perf`, `refactor`, `revert`, `style`, and `test`.
- Keep descriptions short, direct, and lowercase.
- Keep `.githooks/commit-msg` active with `git config core.hooksPath .githooks`.
- Git-generated merge commit messages are exempt from the Conventional Commits format.

## Releases

- Every push to `main`, including each merged pull request, must publish an AutoMod AI Profiles zip release.
- Package the complete `AutoMod` directory as `AutoMod.zip`.

# Agent Instructions

## Commit Messages

- Use Conventional Commits for every authored commit.
- Use `type: description` or `type(scope): description`.
- Allowed types are `build`, `chore`, `ci`, `docs`, `feat`, `fix`, `perf`, `refactor`, `revert`, `style`, and `test`.
- Keep descriptions short, direct, and lowercase.
- Keep `.githooks/commit-msg` active with `git config core.hooksPath .githooks`.
- Git-generated merge commit messages are exempt from the Conventional Commits format.

## Releases

- Every push to `main`, including each merged pull request, must publish an AutoMod zip release.
- Package the complete `AutoMod` directory as `AutoMod.zip`.

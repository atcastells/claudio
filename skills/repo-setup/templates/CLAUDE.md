# <repo-name>

<One sentence: what it is, for whom, on which stack. What an `ls` does not tell.>

## Commands

```bash
<build>       # <what output means it is fine; how long it takes>
<check>        # L0 after each edit: compile tests / typecheck; <time>
<one test>     # L1 while iterating: one test or file; <time>
<module tests> # L2 when a task closes: the crate or package you touched; <time>
<test>         # L3 once per wave and before the PR: whole suite; <how many tests, time>
<slow tests>   # only when the change touches that area: e2e, UI; <time> (omit if none)
<lint>        # <>
<start>       # <>
```

## Structure

<What is new and what is legacy. Where not to extend. What an `ls` does not tell.>

## Conventions

- Code in English. Comments only when the logic is not obvious. No emojis.
- <naming, aliases, the repo's own patterns>
- Tests are mandatory for business logic. Before proposing a commit: `<test>`
  and `<lint>`.
- Keep test output in a file (`2>&1 | tee`) and read it from there; do not
  run a test again if nothing changed. Run the narrowest tier that answers.
- At most 3 new tests per task, one per behavior: error variants in one table
  test, round-trips in one property test.

## Security

- NEVER log passwords, tokens, or customers' personal or tax data.
- NEVER commit `.env*`, certificates or keystores. Secrets live in the secrets
  manager and are injected through environment variables.
- NEVER point at production from development.
- <domain-specific rules: soft delete, sanitization, etc.>

## Git

- NEVER run `git commit`, `push`, `merge`, `rebase`, `reset`, `stash`, `tag`,
  `cherry-pick`. Git writes belong to the developer.
- `checkout` and `branch` only when the developer explicitly asks.
- Base branch: `<master|main>`.

## What Claude gets wrong

<Empty at first. When Claude repeats a mistake, `/raise-correction` looks for a
type, lint rule, test or hook that stops it; it goes here only if none can.>

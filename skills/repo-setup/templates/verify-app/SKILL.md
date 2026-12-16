---
name: verify-app
description: Starts this app, reaches the feature a change touched and leaves proof that it works (screenshot, trace, request and response, command output). Use it before saying a change to the app is done, and whenever the verifier checks one.
---

# Verify this app

Proof that the change works for whoever uses the app, not only that it builds.

1. Read `feature-map.md`, next to this file: how to start the app, how to reach
   each feature and what proves it.
2. Check that its configuration points to local or test services (the name of
   the host, never a secret's value). If it points to production, stop and say
   so. Then start it with its **Start** command, and stop it when you finish.
3. Go through the feature the change touched as a user would, plus the error
   path if it has one:
   - web: <the repo's browser tool, e.g. Playwright> and a screenshot;
   - API: real requests to the local server, with request and response saved;
   - command or job: run it with fictitious data and save the output.
4. Save the proof in `.sdlc/<slug>/evidence/` as
   `<feature>-<what it shows>.<ext>`, without `Authorization`, cookies or
   tokens. If git does not ignore that folder (`git check-ignore`), use a
   temporary one. Open the proof: an image of a blank page or an error proves
   nothing.
5. Report each file and what it shows. Say what you could not check, and why.

## Rules

- Fictitious data only. No customer data, credentials or sensitive business
  data in a screenshot, a trace or a saved response.
- A feature that is new, or is reached another way, changes `feature-map.md`
  in the same change.
- This proves that it works. Speed and code quality are checked elsewhere.

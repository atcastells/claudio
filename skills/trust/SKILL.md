---
name: trust
description: Trust level of this repo — /trust shows it, /trust 1 (supervised, one session at a time) or /trust 2 (the agent may propose parallel sessions) sets it in .claude/workflow.json. Only the user changes it, by typing the command.
disable-model-invocation: true
---

# Trust level

The `mode` hook has already read or written the level before you see this: its
notice says the current one. Repeat it in one sentence and, for 2, read the
skill `parallel` before proposing another session. If there is no notice, say
that the hook did not run and that nothing changed; do not write the file
yourself. The change is in the main checkout's `.claude/workflow.json`, which
the developer commits if the whole team should share it.

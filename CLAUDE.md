# CLAUDE.md — docker


## General
- Docker should work independently of buildx
- Keep @README.md in sync for user-relevant changes
- Never run `docker build` without explicit user confirmation.

## Working on an issue
- "Work on #N" (or similar) means DISCUSS first, not DO. Read the issue and
  investigate read-only (code, docs, upstream sources) as needed, then present:
  what you found, the proposed change, options with trade-offs, and a
  recommendation. Then stop and wait.
- No file edits, builds, or issue comments until I give an explicit go for the
  proposed change.
- When all the work for an issue is done and on disk, finish by staging
  exactly the files that belong to the issue (`git add <files>`, nothing
  unrelated), then run the `commit-msg` skill and show me the drafted commit
  message (with `Closes #N`, or `Refs #N` if parts of the issue are still
  open). Staging is the only git write allowed here: never commit or push.

## Asking for decisions
- Never use multiple-choice question lists (the AskUserQuestion tool). When a
  decision is needed, state the options, trade-offs and a recommendation in
  plain text, ask in prose, and wait for the answer.

## Document all files 
- Header comment stating the purpose of the file
- Document individual sections and commands in the dockerfile and all other files, 
  in case of doubt -- doc it



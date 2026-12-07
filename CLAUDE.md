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

## Asking for decisions
- Never use multiple-choice question lists (the AskUserQuestion tool). When a
  decision is needed, state the options, trade-offs and a recommendation in
  plain text, ask in prose, and wait for the answer.

## Document all files 
- Header comment stating the purpose of the file
- Document individual sections and commands in the dockerfile and all other files, 
  in case of doubt -- doc it



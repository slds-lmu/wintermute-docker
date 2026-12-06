# CLAUDE.md — docker


## General
- Docker should work independently of buildx
- Keep @README.md in sync for user-relevant changes
- Never run `docker build` without explicit user confirmation.

## Asking for decisions
- Never use multiple-choice question lists (the AskUserQuestion tool). When a
  decision is needed, state the options, trade-offs and a recommendation in
  plain text, ask in prose, and wait for the answer.

## Document all files 
- Header comment stating the purpose of the file
- Document individual sections and commands in the dockerfile and all other files, 
  in case of doubt -- doc it



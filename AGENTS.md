# CamelotKit: notes for coding agents

This repo holds open-source addons for Camelot AI: Agent Skills (`skills/`), `.camelot/rules` packs (`rules/`), and stage prompt templates (`prompts/`). It's public, so never add secrets, customer data, or private notes.

- Follow `CONTRIBUTING.md`. Each addon is one folder with its own README, it works across agent tools, and its scripts are bash 3.2 compatible.
- After changing scripts, run `bash -n` on every `*.sh` file, and `shellcheck` if it's available.
- After adding or renaming a skill, run `./install.sh --check`, update the skills table in `README.md`, and add an entry to `CHANGELOG.md`.
- Skills in `skills/` are linked into users' home directories by `install.sh`. Moving or renaming a skill folder breaks existing links, so note it in `CHANGELOG.md`.

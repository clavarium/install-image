# Contributing

- **Everything in English:** code, comments, docs, messages, commit messages.
- **Other languages only in `i18n/`:** translation files such as
  `cidata/clavarium/i18n/fr.sh`. Each script keeps its English strings; a
  translation replaces them.
- **No personal data:** no names of people or companies, no e-mail addresses
  (use `example.org`), no home paths, no machine addresses.
- **Commits by the project identity only.** No assistant signs anything: no
  co-author trailer, no session link, no assistant in the author field.
- **Run the hooks.** Once per clone:

      git config core.hooksPath hooks

  `pre-commit` and `commit-msg` refuse French outside `i18n/`, an assistant
  signature, and (through `hooks/guard.sh`) the names the leak guard knows.
  The guard lives outside the repository; point to it with
  `git config parley.guard <path>`. `pre-push` runs the whole suite,
  `sh tools/check.sh`, which ends with `fail 0` when all is green.

# Contributing

## Ready to merge

The merge bot evaluates a pull request against this section. Every item below has to be true before the pull request is merged.

### Required checks

Run `scripts/check.sh` from the repository root. It checks the root package, `shared/`, and `client/`. In each package it runs `gleam format --check`, `gleam build --warnings-as-errors`, `gleam test`, and glinter. A `gleam.toml` for any other package fails the script, including when you name one package. Each package it finds needs an entry in `lint-baseline.json`. `build/`, `_build/`, and `deps/` are ignored.

glinter counts are compared with `lint-baseline.json`. A higher total or a higher per-rule count fails the script. Do not raise a count in that file. When a change touches a file that already has a finding, fix a cheap finding in that file and run `scripts/check.sh --update-lint-baseline` in the same change. That command writes the lower counts and exits non-zero if a count would rise.

`scripts/check.sh` is the local Gleam gate. The CI workflow must be green before merge. It runs `scripts/check.sh` for the root package, `shared/`, and `client/`, and it runs `mix format --check-formatted` and `mix hex.audit` in `elixir/`. The same workflow runs `scripts/a11y.sh` in the `a11y` job, `node design/tokens/scripts/check_tokens.mjs` in the `tokens` job, and `scripts/eval.sh` in the `eval` job. `scripts/eval.sh` exits 0 when every eval case passes and exits 1 when an eval fails. It uses stubbed replies. It does not call a provider and it does not read an API key. A failure in the `a11y` job, the `tokens` job, or the `eval` job fails the workflow, so it blocks merge and the Fly deploy.

`scripts/token-gate.sh` starts the app and runs `node design/tokens/scripts/check_tokens.mjs`. The script reads `/static/styles.css` and `/static/tokens.css` over HTTP. A passing log prints `stylesheet fails 0`, `focus surfaces failed 0`, and `failed 0`. The log also prints `served CSS checks failed 0`. A failed row in the stylesheet contrast report fails the job. The served sheet also fails the job when a focus-ring rule is missing, a `var()` name is not defined by the token JSON or the stylesheet, or `/static/tokens.css` differs from the token JSON. The `tokens` job uploads that log and the contrast reports as the `token-contrast` artifact.

`scripts/a11y.sh` builds `priv/static/client.js`, starts `gleam run` on port 8080 in its own process group, and checks `http://127.0.0.1:8080`. If that port already answers, the script exits before the build unless `A11Y_BASE_URL` is set, which scans that server and leaves it running. INT and TERM exit through the same cleanup as EXIT, so Ctrl+C kills the process group instead of leaving the server listening. The script does not call a model and does not read an API key.

`@axe-core/playwright` is the merge bar. It runs the key views in `a11y/axe.spec.ts` in dark and light, at 360px and 1280px. The empty form and the results view also run in light with forced colours. Light and forced-colours runs inject `design/tokens/build/light.css` through `a11y/light-remap.css`. The tags are `wcag2a`, `wcag2aa`, `wcag21aa`, and `wcag22aa`. A serious or critical violation fails the job. The bar is 0. `forcedColorsRuleIds` in `a11y/key-views.ts` is the only allow-list for violations, and it applies only to the forced-colours runs. That list is empty.

Axe also files some `color-contrast` results as incomplete when it cannot resolve a gradient or a pseudo-element. A serious or critical incomplete `color-contrast` node fails the job unless its target is an exact string in `incompleteContrastAllowlist` in `a11y/incomplete-contrast.ts`. A privacy `a`, or a stage-card descendant that is not listed, fails. The product link and Analyze button have no waiver. Each allowed node is written next to the axe JSON as `*.incomplete-contrast.txt` in the `axe-results` artifact.

The API key step is a skipped test marked PENDING until the just-in-time key step ships.

Lighthouse CI (`@lhci/cli`) runs on `/` only. It asserts `categories:accessibility` at minScore 1.0. The score is a trend. A passing Lighthouse score does not waive an axe violation.

Results, Loading, and Server Problem stub `POST /analyze` in the browser. Offline aborts that request.

### Required evidence in the PR description

The pull request description must include:

- The `scripts/check.sh` output.
- A screenshot or `curl` output of the user-visible result when the change has one.
- For an accessibility change: the CI run on the head commit, the `axe-results` artifact, and the `lighthouse-reports` artifact.
- For a design-token change: the CI run on the head commit and the `token-contrast` artifact. The log prints `stylesheet fails 0`, `focus surfaces failed 0`, the pair count, and `failed 0`.
- A CI run where a deliberate contrast break failed the `tokens` job. That commit is not the merged commit.
- Screenshots of the running app for the empty form with Seedling selected, a field error, loading, stubbed results, a server problem, and offline. Include dark and light, at 360 and 1280.
- The rule ids in `forcedColorsRuleIds` when that list is not empty.
- A CI run where a deliberate serious or critical break failed the axe job. That commit is not the merged commit.

### PR and commit conventions

- The branch name and the pull request title include the Linear ID, for example `NES-150`.
- The pull request description links the Linear ticket.

### Merge style

Squash merge.

### Releases and versioning

Every merge to main runs CI. Fly.io deploys the latest commit on main through [.github/workflows/fly-deploy.yml](.github/workflows/fly-deploy.yml) only after CI succeeds on it. Re-running CI for an older commit does not deploy. There is no versioning yet.

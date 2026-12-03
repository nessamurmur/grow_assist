# Agent notes

Prove a change with [verify-grow-assist](.agents/skills/verify-grow-assist/SKILL.md), then follow [Ready to merge](CONTRIBUTING.md#ready-to-merge) before opening a pull request. The skill is plain markdown in this repository. It is not a bot skill-store entry.

## Stack

Gleam on the BEAM. The server in `src/` is Wisp and Mist. The browser UI in `client/` is Lustre and targets JavaScript. `shared/` holds the analysis types, the prompt filler, and the shell view, and both the server and `client/` import it.

## ReqLLM

One thin, tested Elixir wrapper is the only ReqLLM surface.

- Option maps use atom keys.
- Raises become `{:error, _}`.
- `generate_object` is decoded into Gleam types with `gleam/dynamic`.
- The hardcoded model is `inkling-2-small` on hosted Ollama (`https://ollama.com/v1`). The bearer key is the pasted key on the grower path. The over-cap operator account never reaches this wrapper. ReqLLM's `:ollama` provider does not send that header, so the wrapper uses ReqLLM's OpenAI-compatible provider with `openai_compatible_backend: :ollama`. If `generate_object` fails, the wrapper falls back to JSON-mode text and the same Gleam decoder.

Agents must not invent their own `@external` bindings.

## API keys

Keys are bring-your-own. The browser holds the key and sends it on each request. The server never persists the key and never logs it.

The operator test account is the exception. That analyze is charged to the operator, not the pasted key. The cap counts analyze requests on that account, one per request, for the life of the fixture. The account starts at 1 used request of 1 allowed, so the server refuses the next analyze before the ReqLLM wrapper runs. An under-cap operator account uses `GROW_ASSIST_OPERATOR_KEY` when that variable is set. It is unset here, and the page does not offer that account.

## How to prove work

- Types and static checks: `scripts/check.sh` from the repository root. It runs `gleam format --check`, `gleam build --warnings-as-errors`, `gleam test`, and the glinter baseline for the root package, `shared/`, and `client/`. A `gleam.toml` for any other package fails the script. Each package it finds needs an entry in `lint-baseline.json`.
- Property tests with qcheck where a property covers more than another hand-picked example.
- End to end, as the user, on the running server.

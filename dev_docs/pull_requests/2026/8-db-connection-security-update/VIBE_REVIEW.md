# Review of recent changes on `main` (through PR #8, `be86933`)

Scope: the recent commits leading up to and including the PR #8 merge — the
0.8.0 dependency refreshes (`0f8cd92`…`06f3647`), the `phoenix_kit` floor bump
to `>= 3.5.0 and < 4.0.0` (`0597490`), and PR #8's `db_connection` 2.10.3
security update (`3709917`, merged in `be86933`).

## How it was validated

- `mix test` — 49 tests, 0 failures (incl. the PostgreSQL integration tests;
  `phoenix_kit_referrals_test` is up).
- `mix precommit` — exit 0: `compile --force --warnings-as-errors`,
  `deps.unlock --check-unused`, `mix hex.audit` ("No retired or security
  advisory packages found"), `format --check-formatted`, `credo --strict`
  (193 mods/funs, no issues), `dialyzer` (Total errors: 0).

## Findings

### IMPROVEMENT - MEDIUM (fixed) — stale docs left by the `0597490` floor bump

`0597490` raised the core pin in `mix.exs`/`README.md` to `>= 3.5.0 and < 4.0.0`
and added `@impl PhoenixKit.Module` to `js_sources/0`, but missed three spots
that still described the old world:

- `AGENTS.md` "External Dependencies" listed **PhoenixKit (`~> 1.7`)**.
- `AGENTS.md` "JS Hook Bundle" said `js_sources/0` has **no `@impl`** because
  "older core releases don't declare this callback" — the 3.5.0 floor does
  declare it, and the code now carries the annotation.
- `test/phoenix_kit_referrals_test.exs` (`access_gate_available?/0` test)
  commented that "`~> 1.7` spans cores from before the gate existed".

Fixed all three to match the code. Docs and code now agree.

### NITPICK (considered, left as-is) — `access_gate_available?/0` probe

`lib/phoenix_kit_referrals.ex:678` still probes
`Code.ensure_loaded?(PhoenixKit.Users.Referrals) and function_exported?(...,
:access_required?, 0)`. Under the 3.5.0 floor this is always `true` (a test pins
that core 3.10.0 exports `access_required?/0`), so it is redundant — but it is a
deliberate cross-module rename guard (see its docstring and the test that asserts
it tracks `function_exported?/3`), not an older-core fallback of the kind
`0597490` removed. Left unchanged.

### BUG - MEDIUM (pre-existing, not from these changes; documented, not fixed here) — `clear_beneficiary` never clears in edit mode

`lib/phoenix_kit_referrals/web/form.ex`, `handle_event("clear_beneficiary", ...)`:

```elixir
updated_changes = Map.delete(current_changes, :beneficiary)
```

- The beneficiary lives under `:beneficiary_uuid` (set by `select_beneficiary`
  and `put_generated_code`), not `:beneficiary`, so the delete is a no-op on the
  changeset.
- The form posts under `phoenix_kit_referrals` (`for={@changeset}` on a
  `%PhoenixKitReferrals{}`), so the hidden `referrals[beneficiary]` /
  `referrals[beneficiary_uuid]` inputs in `form.html.heex` land in
  `params["referrals"]` and are ignored; `save_code`/`validate_code` read
  `params["phoenix_kit_referrals"]` and only inject `beneficiary_uuid` when
  `selected_beneficiary` is non-nil.

Net effect: in **edit** mode, clicking "clear selection" hides the chip
(`selected_beneficiary` → `nil`) but `save_code` then omits `beneficiary_uuid`,
so `cast/4` leaves the existing column untouched — the beneficiary is never
actually cleared in the DB. (In new mode it stays `nil` anyway, so only edit
mode is affected.)

Not fixed here because this library has no LiveView test harness to lock the
fix in; the context-level clear (`update_code(code, %{beneficiary_uuid: nil})`)
already works. Recommended fix for a follow-up with a host-app/LiveView test:
delete `:beneficiary_uuid` from the changes **and** have `save_code` send
`"beneficiary_uuid" => nil` when the loaded code had a beneficiary but
`selected_beneficiary` is now `nil`.

### PR #8 (`db_connection` 2.10.3, EEF-CVE-2026-133555) — no defects

Lockfile-only change. The entry matches the Hex release metadata for
`db_connection` 2.10.3; Hex lists everything below 2.10.3 as affected by
EEF-CVE-2026-133555. `mix hex.audit` on the merged tree reports no advisories,
and the full gate passes. Confirms the existing `CODEX_REVIEW.md`.

## Not done

No version bump, CHANGELOG edit, tag, or publish — releasing is a separate,
explicitly requested step.

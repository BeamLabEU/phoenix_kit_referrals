# Review of PR #10: Use core's shared pieces (migration reader and components)

Author: mdon. Merged 2026-12-31, reviewed against core 3.15.0 (the release that carries
`PhoenixKit.Migrations.ModuleChain` and `PhoenixKit.Utils.Date.strftime/2`). PR #9 (closed) is
folded into it.

**Verdict:** correct on core 3.15.0. The merge needed the core floor raised, and the review
fixed the points below in the follow-up commit.

## Checked and correct

- **Version reader.** `ModuleChain` reads the same `pkref_schema:<N>` marker and gives the same
  answers as the old reader; `migrations_version_test.exs` covers each marker form. The one
  difference is intended: an unreadable catalog raises instead of reading as 0.
- **Prefix rules** are now core's (lower case, length cap). A prefix they refuse is one core's
  own install refuses too.
- **V1's statements** are the same but for the guard's dollar-quote tag (`$pk_guard$`).
- **Picker contract** (`q` echoed, rows, `picker_staged`) matches the `SearchPicker` hook.

## Findings

### BUG - HIGH (fixed): the package allowed a core it does not compile against

The PR left the requirement at `>= 3.14.1`, but `ModuleChain` first ships in 3.15.0. A host on
3.14.1 would have resolved the package and failed to compile. The floor is now 3.15.0 in
`mix.exs`, README, AGENTS.md and the pin conformance test, which rejects 3.14.1.

### BUG - MEDIUM (fixed): the reader tests never ran

`migrations_version_test.exs` was tagged `:needs_unreleased_core` and excluded by default. That
core is released, so the tag and the exclusion are gone.

### BUG - MEDIUM (fixed): a picked organization showed its placeholder address

An organization managed by its members has an `.invalid` address in `email`. `search_users/1`
answers with the contact address, but the pick now reloads the user, so the card printed the
placeholder. An organization with no contact address gave an empty row in the list. All pages now
name a user through `PhoenixKitReferrals.Web.UserLabel`. The list and overview pages had printed
the placeholder before this PR too.

### BUG - MEDIUM (fixed, older than this PR): a saved beneficiary could not be cleared

Recorded in PR #8's `VIBE_REVIEW.md` and left open there. `clear_beneficiary` deleted a key that
does not exist (`:beneficiary`), and saving left `beneficiary_uuid` out, so the row kept its
beneficiary. The form now always sends the selection, `nil` included. The two hidden
`referrals[...]` inputs, which nothing read, are removed.

Side effect: editing a code whose beneficiary account was deleted clears the dangling uuid. The
pages already showed "None" for it.

### BUG - HIGH (fixed, older than this PR): the usage limits could not be changed

On the settings page both limit fields re-saved the old number. The handlers read
`phx-value-max_*`, which is the rendered number; LiveView sends the typed one as `"value"`. The
closed PR #3 had found this, and its fix never reached `main`. Only the bug is fixed here, not
that PR's redesign.

### NITPICK (fixed)

- The picker's "Adding…" row was not translated; `adding_label` is passed, with et and ru.
- The version marker is written with `ModuleChain.version_comment/3`, so core's module both
  writes and reads it. The SQL is unchanged.
- The form had four copies of "changeset for new or edit"; there is now one.

### NITPICK (left as is)

- One typed character shows "No matches", though the search starts at two. The picker has no
  "keep typing" state; that belongs in core.
- Overview dates are UTC, as before. Core 3.15.0's `Utils.Date.for_viewer/3` could show them in
  the reader's time zone.

## Tests

`test/integration/web_events_test.exs` is new: pick, clear, save, search and malformed events on
the form, the organization label, and the settings limits. The package has no endpoint, so it
calls the handlers on a bare socket and renders the templates. The browser hook was read, not run.

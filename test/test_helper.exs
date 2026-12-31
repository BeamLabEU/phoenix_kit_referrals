# Two levels:
#
#   * unit — behaviour, schemas, conformance and the migration SQL as data.
#     Always run, no database needed.
#   * integration — tagged `:integration`; need PostgreSQL and are excluded
#     automatically when it is unavailable.
#
# First-time setup:
#
#   createdb phoenix_kit_referrals_test
#
# Core's schema is built by `PhoenixKit.Migration.ensure_current/2`, the same
# call a host app makes; since core 3.0 that no longer creates this module's
# tables, so this module's own chain (`PhoenixKitReferrals.Migrations`) runs on
# top and creates them, as `mix phoenix_kit.update` runs it.

alias PhoenixKitReferrals.Migrations
alias PhoenixKitReferrals.Test.Repo, as: TestRepo

db_name = Application.get_env(:phoenix_kit_referrals, TestRepo)[:database]

repo_available =
  try do
    {:ok, _} = TestRepo.start_link()

    # `start_link/0` connects lazily; ask a question first.
    TestRepo.query!("SELECT 1")
    PhoenixKit.Migration.ensure_current(TestRepo, log: false)

    # `up/1` needs an `Ecto.Migration` run; the SQL is data, so replay it.
    if Migrations.migrated_version_runtime() < Migrations.current_version() do
      Enum.each(Migrations.up_statements("public"), &TestRepo.query!/1)
    end

    Ecto.Adapters.SQL.Sandbox.mode(TestRepo, :manual)
    true
  rescue
    e ->
      IO.puts("""

        Integration tests excluded — could not reach "#{db_name}".
        Run: createdb #{db_name}

        (#{Exception.message(e)})
      """)

      false
  end

exclude = if repo_available, do: [], else: [:integration]

# Tests for behaviour that exists in local core but not in the released pin.
# They fail against Hex because the feature isn't there yet, so the default
# run skips them:
#
#     PHOENIX_KIT_PATH=../phoenix_kit mix test --include needs_unreleased_core
#
# Currently: PhoenixKit.Migrations.ModuleChain (the shared migration-version
# reader). Delete each from the tests and this line once the pin catches up.
exclude = exclude ++ [:needs_unreleased_core]

ExUnit.start(exclude: exclude)

defmodule PhoenixKitReferrals.Integration.MigrationsBuildAloneTest do
  @moduledoc """
  This module's chain builds its two tables exactly as core 2.x's chain did, on
  a database where core did not create them — which, since core 3.0, is every
  fresh install (core's `dev_docs/plans/2026-10-25-module-table-ownership.md`).

  `PhoenixKit.TestSupport.ModuleChainCheck` does the work in a scratch schema
  of its own, through `Ecto.Migrator` — so `ExUnit.Case`, not `DataCase`, and
  `async: false`.
  """
  use ExUnit.Case, async: false

  alias PhoenixKit.TestSupport.ModuleChainCheck
  alias PhoenixKitReferrals.Migrations
  alias PhoenixKitReferrals.Test.Repo

  @moduletag :integration
  @moduletag timeout: :timer.minutes(3)

  test "the chain builds the referral tables without core" do
    assert :ok = ModuleChainCheck.check(Repo, Migrations)
  end
end

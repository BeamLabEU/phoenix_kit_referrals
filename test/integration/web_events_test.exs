defmodule PhoenixKitReferrals.WebEventsTest do
  @moduledoc """
  The admin LiveViews' event handlers, called on a bare socket. This package has
  no endpoint, so the templates are rendered as components, not mounted.
  """
  use ExUnit.Case, async: false

  import Phoenix.LiveViewTest, only: [rendered_to_string: 1]

  alias Ecto.Adapters.SQL.Sandbox
  alias PhoenixKit.Users.Auth.User
  alias PhoenixKitReferrals, as: Referrals
  alias PhoenixKitReferrals.Test.Repo
  alias PhoenixKitReferrals.Web.{Form, Settings, UserLabel}

  @moduletag :integration

  setup do
    :ok = Sandbox.checkout(Repo)
    creator = insert_user!(%{})

    {:ok, code} =
      Referrals.create_code(%{
        code: "KEEP#{System.unique_integer([:positive])}",
        description: "A code",
        max_uses: 5,
        created_by_uuid: creator.uuid
      })

    %{creator: creator, code: code}
  end

  defp insert_user!(attrs) do
    n = System.unique_integer([:positive])

    %User{email: "user#{n}@example.com", username: "user#{n}", hashed_password: "x"}
    |> Map.merge(attrs)
    |> Repo.insert!()
  end

  defp managed_org!(attrs) do
    insert_user!(
      Map.merge(
        %{
          email: "org-#{System.unique_integer([:positive])}@managed.invalid",
          account_type: "organization",
          organization_name: "Acme Works",
          managed_by_members: true
        },
        attrs
      )
    )
  end

  defp edit_form(code, beneficiary) do
    %Phoenix.LiveView.Socket{
      assigns: %{
        __changed__: %{},
        flash: %{},
        mode: :edit,
        code: code,
        page_title: "Edit Referral",
        changeset: Referrals.changeset(code, %{}),
        selected_beneficiary: beneficiary
      }
    }
  end

  defp event(view, name, params, socket) do
    {:noreply, socket} = view.handle_event(name, params, socket)
    socket
  end

  defp pushed(socket, name) do
    for [^name, payload] <- socket.private[:live_temp][:push_events] || [], do: payload
  end

  defp html(socket), do: socket.assigns |> Form.render() |> rendered_to_string()

  defp save(socket, params \\ %{}),
    do: event(Form, "save_code", %{"phoenix_kit_referrals" => params}, socket)

  describe "beneficiary" do
    test "a picked user is saved, and shown in place of the search", %{code: code} do
      user = insert_user!(%{first_name: "Mari", last_name: "Maasikas"})
      socket = edit_form(code, nil)
      assert html(socket) =~ ~s(phx-hook="SearchPicker")

      socket = event(Form, "picker_pick", %{"uuid" => user.uuid}, socket)
      assert [_] = pushed(socket, "picker_staged")

      page = html(socket)
      assert page =~ user.email
      assert page =~ "Mari Maasikas"
      refute page =~ ~s(phx-hook="SearchPicker")

      save(socket)
      assert Referrals.get_code!(code.uuid).beneficiary_uuid == user.uuid
    end

    test "clearing a saved beneficiary clears it in the database", %{code: code} do
      user = insert_user!(%{})
      {:ok, code} = Referrals.update_code(code, %{beneficiary_uuid: user.uuid})

      socket = event(Form, "clear_beneficiary", %{}, edit_form(code, user))
      assert html(socket) =~ ~s(phx-hook="SearchPicker")

      params = %{"phoenix_kit_referrals" => %{"description" => "Edited"}}
      socket = event(Form, "validate_code", params, socket)
      save(socket, %{"description" => "Edited"})

      saved = Referrals.get_code!(code.uuid)
      assert saved.beneficiary_uuid == nil
      assert saved.description == "Edited"
    end

    test "saving other fields keeps the beneficiary", %{code: code} do
      user = insert_user!(%{})
      {:ok, code} = Referrals.update_code(code, %{beneficiary_uuid: user.uuid})

      code |> edit_form(user) |> save(%{"description" => "Edited"})

      saved = Referrals.get_code!(code.uuid)
      assert {saved.beneficiary_uuid, saved.description} == {user.uuid, "Edited"}
    end

    test "the search answers with the query it was asked, and rows to pick", %{code: code} do
      user = insert_user!(%{email: "zebra-picker@example.com", first_name: "Zed"})
      socket = event(Form, "picker_search", %{"q" => "zebra-picker"}, edit_form(code, nil))

      assert [%{q: "zebra-picker", has_more: false, results: [row]}] =
               pushed(socket, "picker_results")

      assert row.uuid == user.uuid
      assert row.label == "zebra-picker@example.com"
      assert row.sublabel == "@#{user.username} · Zed"
    end

    test "malformed picker events change nothing", %{code: code} do
      socket = edit_form(code, nil)

      for {name, params} <- [
            {"picker_search", %{}},
            {"picker_search", %{"q" => 1}},
            {"picker_pick", %{}}
          ] do
        assert event(Form, name, params, socket) == socket
      end

      assert event(Form, "picker_pick", %{"uuid" => "nope"}, socket).assigns.selected_beneficiary ==
               nil
    end

    test "an organization's placeholder address is never shown", %{code: code} do
      reachable = managed_org!(%{contact_email: "office@acme.example"})
      nameless = managed_org!(%{contact_email: nil, organization_name: "Silent Partners"})

      assert UserLabel.user_label(reachable) == "office@acme.example"
      assert UserLabel.user_label(nameless) == "Silent Partners"
      assert UserLabel.user_label(nil) == nil

      socket = event(Form, "picker_search", %{"q" => "Silent Partners"}, edit_form(code, nil))
      assert [%{results: [%{label: "Silent Partners"}]}] = pushed(socket, "picker_results")

      page = html(event(Form, "picker_pick", %{"uuid" => reachable.uuid}, socket))
      assert page =~ "office@acme.example"
      refute page =~ ".invalid"
    end
  end

  describe "settings limits" do
    # LiveView sends a blurred input's typed text as "value"; a phx-value-*
    # attribute of the element carries what the server rendered, not the edit.
    test "a blur saves the number that was typed" do
      assigns = %{__changed__: %{}, flash: %{}, max_uses_per_code: 100, max_codes_per_user: 10}
      socket = %Phoenix.LiveView.Socket{assigns: assigns}

      event(Settings, "update_max_uses_per_code", %{"value" => "42"}, socket)
      event(Settings, "update_max_codes_per_user", %{"value" => "7"}, socket)

      assert Referrals.get_max_uses_per_code() == 42
      assert Referrals.get_max_codes_per_user() == 7
    end

    test "the inputs do not send the rendered number beside the typed one" do
      page =
        %{
          __changed__: %{},
          flash: %{},
          referral_codes_enabled: true,
          referral_codes_required: false,
          access_gate_available: true,
          grandfather_existing: true,
          max_uses_per_code: 100,
          max_codes_per_user: 10
        }
        |> Settings.render()
        |> rendered_to_string()

      assert page =~ ~s(phx-blur="update_max_uses_per_code")
      refute page =~ "phx-value-max_"
    end
  end
end

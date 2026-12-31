defmodule PhoenixKitReferrals.Web.Form do
  @moduledoc """
  Referral code form LiveView for PhoenixKit admin panel.

  Provides form interface for creating and editing user referral codes.
  """
  use PhoenixKitWeb, :live_view
  # Rebind gettext macros to the referrals module's own catalogs (priv/gettext).
  use Gettext, backend: PhoenixKitReferrals.Gettext

  import PhoenixKitReferrals.Web.UserLabel, only: [user_label: 1]

  require Logger

  alias PhoenixKit.Settings
  alias PhoenixKit.Users.Auth
  alias PhoenixKitReferrals, as: Referrals
  alias PhoenixKitReferrals.Paths

  def mount(params, _session, socket) do
    code_uuid = params["code_uuid"]
    mode = if code_uuid, do: :edit, else: :new

    # Get project title from settings
    project_title = Settings.get_project_title()

    socket =
      socket
      |> assign(:mode, mode)
      |> assign(:code_uuid, code_uuid)
      |> assign(:page_title, page_title(mode))
      |> assign(:project_title, project_title)
      |> assign(:selected_beneficiary, nil)
      |> load_code_data(mode, code_uuid)
      |> load_form_data()

    {:ok, socket}
  end

  def handle_params(_params, uri, socket) do
    {:noreply, assign(socket, :url_path, URI.parse(uri).path)}
  end

  def handle_event("validate_code", params, socket) do
    # Form name comes from the changeset's struct module (%PhoenixKitReferrals{}),
    # not the "referrals" module key — Phoenix derives it via
    # Phoenix.Naming.resource_name/1, e.g. `to_form(changeset).name`.
    code_params = Map.get(params, "phoenix_kit_referrals", %{})

    changeset =
      socket
      |> code_changeset(put_beneficiary(code_params, socket))
      |> Map.put(:action, :validate)

    socket =
      socket
      |> assign(:changeset, changeset)

    {:noreply, socket}
  end

  def handle_event("save_code", params, socket) do
    # Form name comes from the changeset's struct module (%PhoenixKitReferrals{}),
    # not the "referrals" module key — Phoenix derives it via
    # Phoenix.Naming.resource_name/1, e.g. `to_form(changeset).name`.
    code_params = Map.get(params, "phoenix_kit_referrals", %{})

    updated_code_params = put_beneficiary(code_params, socket)

    case socket.assigns.mode do
      :new -> create_code(socket, updated_code_params)
      :edit -> update_code(socket, updated_code_params)
    end
  end

  def handle_event("generate_code", _params, socket) do
    case Referrals.generate_unique_code() do
      {:ok, random_code} ->
        {:noreply, put_generated_code(socket, random_code)}

      {:error, :no_unique_code} ->
        {:noreply, put_flash(socket, :error, generate_failed_message())}
    end
  end

  # The beneficiary typeahead is core's `<.search_picker>`: it sends the
  # query here and draws the rows it gets back.
  def handle_event("picker_search", %{"q" => query}, socket) when is_binary(query) do
    rows =
      if String.length(String.trim(query)) >= 2 do
        query |> Auth.search_users() |> Enum.map(&picker_row/1)
      else
        []
      end

    {:noreply, push_event(socket, "picker_results", %{q: query, results: rows, has_more: false})}
  end

  def handle_event("picker_pick", %{"uuid" => user_uuid}, socket) when is_binary(user_uuid) do
    socket =
      user_uuid
      |> Auth.get_user()
      |> then(&assign_beneficiary(socket, &1))
      |> push_event("picker_staged", %{})

    {:noreply, socket}
  end

  # A search or pick without the picker's shape.
  def handle_event(event, _params, socket) when event in ["picker_search", "picker_pick"],
    do: {:noreply, socket}

  def handle_event("clear_beneficiary", _params, socket) do
    {:noreply, assign_beneficiary(socket, nil)}
  end

  def handle_event("cancel", _params, socket) do
    {:noreply, push_navigate(socket, to: Paths.index())}
  end

  # Private functions

  # Selects a user (or nobody) as the beneficiary, keeping the other edits.
  defp assign_beneficiary(socket, user) do
    changes = Map.put(socket.assigns.changeset.changes, :beneficiary_uuid, user && user.uuid)

    socket
    |> assign(:changeset, code_changeset(socket, changes))
    |> assign(:selected_beneficiary, user)
  end

  # The selection lives in the socket, not in a form field. "Nobody" is sent as
  # an explicit nil: a missing key would leave a saved beneficiary in place.
  defp put_beneficiary(code_params, socket) do
    beneficiary = socket.assigns.selected_beneficiary
    Map.put(code_params, "beneficiary_uuid", beneficiary && beneficiary.uuid)
  end

  defp code_changeset(socket, attrs),
    do: Referrals.changeset(socket.assigns.code || %Referrals{}, attrs)

  defp picker_row(user) do
    label = user_label(user) || gettext("Unknown")

    %{
      kind: "user",
      uuid: user.uuid,
      label: label,
      sublabel: user |> user_details() |> Enum.reject(&(&1 == label)) |> Enum.join(" · ")
    }
  end

  # The "@username" and the name, whichever the user has.
  defp user_details(user) do
    name = [user.first_name, user.last_name] |> Enum.reject(&(&1 in [nil, ""])) |> Enum.join(" ")
    handle = if user.username not in [nil, ""], do: "@" <> user.username

    Enum.reject([handle, name], &(&1 in [nil, ""]))
  end

  defp put_generated_code(socket, random_code) do
    changes = Map.put(socket.assigns.changeset.changes, :code, random_code)
    assign(socket, :changeset, code_changeset(socket, changes))
  end

  defp generate_failed_message do
    gettext("Could not generate an unused code. Please try again or enter one manually.")
  end

  defp load_code_data(socket, :new, _code_uuid) do
    assign(socket, :code, nil)
  end

  defp load_code_data(socket, :edit, code_uuid) do
    code = Referrals.get_code!(code_uuid)
    assign(socket, :code, code)
  end

  defp load_form_data(socket) do
    code = socket.assigns.code || %Referrals{}

    # For new codes, initialize with empty changeset (except max_uses, pre-filled
    # from the system default so admins aren't forced to think of a number —
    # still freely editable).
    # For edit mode, initialize changeset with current code data to pre-populate form
    initial_params =
      case socket.assigns.mode do
        :new ->
          %{"max_uses" => Referrals.get_max_uses_per_code()}

        :edit ->
          %{
            "code" => code.code,
            "description" => code.description,
            "max_uses" => code.max_uses,
            "expiration_date" => code.expiration_date,
            "status" => code.status
          }
      end

    changeset = Referrals.changeset(code, initial_params)

    # Load selected beneficiary if editing existing code with beneficiary UUID
    selected_beneficiary =
      case code.beneficiary_uuid do
        nil -> nil
        beneficiary_uuid -> Auth.get_user(beneficiary_uuid)
      end

    socket
    |> assign(:changeset, changeset)
    |> assign(:selected_beneficiary, selected_beneficiary)
  end

  defp create_code(socket, code_params) do
    {code_params_with_creator, user_uuid} = extract_user_info(socket, code_params)

    socket
    |> create_code_with_validation(code_params_with_creator, user_uuid)
    |> then(&{:noreply, &1})
  end

  defp extract_user_info(socket, code_params) do
    case socket.assigns.phoenix_kit_current_user do
      user when not is_nil(user) ->
        params =
          code_params
          |> Map.put("created_by_uuid", user.uuid)

        {params, user.uuid}

      _ ->
        extract_user_from_scope(socket, code_params)
    end
  end

  defp extract_user_from_scope(socket, code_params) do
    case socket.assigns do
      %{phoenix_kit_current_scope: %{user_uuid: user_uuid}} when not is_nil(user_uuid) ->
        params =
          code_params
          |> Map.put("created_by_uuid", user_uuid)

        {params, user_uuid}

      _ ->
        Logger.warning("Socket assigns when current_user is nil: #{inspect(socket.assigns)}")
        {code_params, nil}
    end
  end

  defp create_code_with_validation(socket, code_params_with_creator, user_uuid) do
    case validate_user_limit(user_uuid) do
      {:ok, :valid} -> do_create_code(socket, code_params_with_creator)
      {:error, limit_message} -> put_flash(socket, :error, limit_message)
      nil -> do_create_code(socket, code_params_with_creator)
    end
  end

  defp validate_user_limit(nil), do: nil
  defp validate_user_limit(user_uuid), do: Referrals.validate_user_code_limit(user_uuid)

  defp do_create_code(socket, code_params_with_creator) do
    case Referrals.create_code(code_params_with_creator) do
      {:ok, _code} ->
        socket
        |> put_flash(:info, gettext("Referral created successfully!"))
        |> push_navigate(to: Paths.index())

      {:error, changeset} ->
        socket
        |> assign(:changeset, changeset)
        |> put_flash(:error, gettext("Failed to create referral. Please check the errors below."))
    end
  end

  defp update_code(socket, code_params) do
    case Referrals.update_code(socket.assigns.code, code_params) do
      {:ok, _code} ->
        socket
        |> put_flash(:info, gettext("Referral updated successfully!"))
        |> push_navigate(to: Paths.index())

      {:error, changeset} ->
        socket
        |> assign(:changeset, changeset)
        |> put_flash(:error, gettext("Failed to update referral. Please check the errors below."))
    end
    |> then(&{:noreply, &1})
  end

  defp page_title(:new), do: gettext("New Referral")
  defp page_title(:edit), do: gettext("Edit Referral")
end

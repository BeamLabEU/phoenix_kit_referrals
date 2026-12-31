defmodule PhoenixKitReferrals.Web.Settings do
  @moduledoc """
  Referral codes module settings LiveView for PhoenixKit admin panel.

  Provides module-level configuration and management for the referral codes system.
  """
  use PhoenixKitWeb, :live_view
  # Rebind gettext macros to the referrals module's own catalogs (priv/gettext).
  use Gettext, backend: PhoenixKitReferrals.Gettext

  alias PhoenixKit.Settings
  alias PhoenixKitReferrals, as: Referrals

  def mount(_params, _session, socket) do
    # Get project title from settings
    project_title = Settings.get_project_title()

    # Load referral codes configuration
    referral_codes_config = Referrals.get_config()

    socket =
      socket
      |> assign(:page_title, gettext("Referrals"))
      |> assign(:project_title, project_title)
      |> assign(:referral_codes_enabled, referral_codes_config.enabled)
      |> assign(:referral_codes_required, referral_codes_config.required)
      |> assign(:access_gate_available, Referrals.access_gate_available?())
      |> assign(:grandfather_existing, Referrals.grandfather_existing?())
      |> assign(:max_uses_per_code, referral_codes_config.max_uses_per_code)
      |> assign(:max_codes_per_user, referral_codes_config.max_codes_per_user)

    {:ok, socket}
  end

  def handle_params(_params, uri, socket) do
    {:noreply, assign(socket, :url_path, URI.parse(uri).path)}
  end

  def handle_event("toggle_referral_codes_required", _params, socket) do
    # Since we're sending "toggle", we just flip the current state
    new_required = !socket.assigns.referral_codes_required

    result = Referrals.set_required(new_required)

    case result do
      {:ok, _setting} ->
        socket =
          socket
          |> assign(:referral_codes_required, new_required)
          |> put_flash(
            :info,
            if(new_required,
              do: gettext("Referrals are now required"),
              else: gettext("Referrals are now optional")
            )
          )

        {:noreply, socket}

      {:error, _changeset} ->
        socket =
          put_flash(socket, :error, gettext("Failed to update referrals requirement setting"))

        {:noreply, socket}
    end
  end

  # Core owns the invite-only access gate and reads this setting; the toggle
  # lives here because this is where an operator turns invite-only on, and
  # deciding what happens to the users who are already signed up is part of
  # that same decision. See the "Invite-only access gate" section of
  # `PhoenixKit.Users.Referrals`.
  #
  # Only rendered when the installed core actually has that gate — see
  # `PhoenixKitReferrals.access_gate_available?/0`.
  def handle_event("toggle_grandfather_existing", _params, socket) do
    new_value = !socket.assigns.grandfather_existing

    case Referrals.set_grandfather_existing(new_value) do
      {:ok, _setting} ->
        socket =
          socket
          |> assign(:grandfather_existing, new_value)
          |> put_flash(
            :info,
            if(new_value,
              do: gettext("Existing users keep their access"),
              else: gettext("Existing users must now enter a referral code")
            )
          )

        {:noreply, socket}

      {:error, _changeset} ->
        {:noreply, put_flash(socket, :error, gettext("Failed to update grandfathering setting"))}
    end
  end

  # A blur sends what was typed as "value".
  def handle_event("update_max_uses_per_code", %{"value" => value}, socket) do
    case Integer.parse(value) do
      {max_uses, _} when max_uses > 0 and max_uses <= 10_000 ->
        case Referrals.set_max_uses_per_code(max_uses) do
          {:ok, _setting} ->
            socket =
              socket
              |> assign(:max_uses_per_code, max_uses)
              |> put_flash(
                :info,
                gettext("Maximum uses per referral updated to %{count}", count: max_uses)
              )

            {:noreply, socket}

          {:error, _changeset} ->
            socket =
              put_flash(socket, :error, gettext("Failed to update maximum uses per referral"))

            {:noreply, socket}
        end

      _ ->
        socket =
          put_flash(socket, :error, gettext("Please enter a valid number between 1 and 10,000"))

        {:noreply, socket}
    end
  end

  def handle_event("update_max_codes_per_user", %{"value" => value}, socket) do
    case Integer.parse(value) do
      {max_codes, _} when max_codes > 0 and max_codes <= 1000 ->
        case Referrals.set_max_codes_per_user(max_codes) do
          {:ok, _setting} ->
            socket =
              socket
              |> assign(:max_codes_per_user, max_codes)
              |> put_flash(
                :info,
                gettext("Maximum referrals per user updated to %{count}", count: max_codes)
              )

            {:noreply, socket}

          {:error, _changeset} ->
            socket =
              put_flash(socket, :error, gettext("Failed to update maximum referrals per user"))

            {:noreply, socket}
        end

      _ ->
        socket =
          put_flash(socket, :error, gettext("Please enter a valid number between 1 and 1,000"))

        {:noreply, socket}
    end
  end
end

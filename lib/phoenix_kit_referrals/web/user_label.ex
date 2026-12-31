defmodule PhoenixKitReferrals.Web.UserLabel do
  @moduledoc """
  How the referral pages name a user: by the address they can be reached at.

  An organization managed by its members has an `.invalid` placeholder in
  `email`, so the pages must not print that column directly.
  """

  alias PhoenixKit.Users.Auth
  alias PhoenixKit.Users.Auth.User

  @doc "The user's deliverable email, or their display name without one; `nil` when there is no user."
  @spec user_label(term()) :: String.t() | nil
  def user_label(%User{} = user), do: User.delivery_email(user) || User.display_name(user)

  # A row of `Auth.search_users/1`: its email is already the deliverable one, and
  # it carries no organization name to fall back on.
  def user_label(%{uuid: _, email: email}) when is_binary(email) and email != "", do: email
  def user_label(%{uuid: uuid}) when is_binary(uuid), do: uuid |> Auth.get_user() |> user_label()
  def user_label(_), do: nil
end

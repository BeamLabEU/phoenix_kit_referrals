defmodule PhoenixKitReferrals.GettextCataloguesTest do
  @moduledoc """
  Every language this module ships is complete: each entry of the template is
  there and translated (an empty `msgstr` shows English), none is fuzzy
  (gettext ignores a fuzzy entry), and every placeholder survives.
  """
  use ExUnit.Case, async: true

  alias Expo.Message.{Plural, Singular}

  @root "priv/gettext"
  @translated ~w(et ru uk)

  defp po(locale),
    do: Expo.PO.parse_file!(Path.join([@root, locale, "LC_MESSAGES", "default.po"]))

  defp text(iodata), do: IO.iodata_to_binary(iodata)

  defp keys(messages),
    do: MapSet.new(messages, &{text(&1.msgctxt || ""), text(&1.msgid)})

  defp placeholders(string),
    do: ~r/%\{\w+\}/ |> Regex.scan(string) |> List.flatten() |> MapSet.new()

  defp translations(%Singular{msgstr: msgstr}), do: [text(msgstr)]
  defp translations(%Plural{msgstr: forms}), do: Enum.map(forms, fn {_, s} -> text(s) end)

  # The plural names every placeholder: a singular may spell its number out.
  defp source(%Singular{msgid: msgid}), do: text(msgid)
  defp source(%Plural{msgid_plural: plural}), do: text(plural)

  for locale <- @translated do
    test "#{locale}: every entry of the template, translated, placeholders kept" do
      messages = po(unquote(locale)).messages
      template = Expo.PO.parse_file!(Path.join(@root, "default.pot")).messages

      assert keys(messages) == keys(template)

      for message <- messages do
        msgid = text(message.msgid)
        refute Expo.Message.has_flag?(message, "fuzzy"), "fuzzy: #{msgid}"

        for translation <- translations(message) do
          assert String.trim(translation) != "", "untranslated: #{msgid}"

          assert placeholders(translation) == placeholders(source(message)),
                 "placeholders: #{msgid}"
        end
      end
    end
  end

  test "the Ukrainian catalogue is compiled into the backend" do
    Gettext.with_locale(PhoenixKitReferrals.Gettext, "uk", fn ->
      assert Gettext.gettext(PhoenixKitReferrals.Gettext, "Referrals") == "Реферальні коди"
    end)
  end
end

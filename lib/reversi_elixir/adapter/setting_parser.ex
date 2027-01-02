defmodule ReversiElixir.Adapter.SettingParser do
  @moduledoc "Parses page settings JSON into domain settings."
  alias ReversiElixir.Domain.Setting

  @ints %{
    "Mode" => {:mode, 0..1},
    "Type" => {:level, 0..3},
    "Assist" => {:assist, 0..1},
    "GameSpd" => {:speed, 0..2},
    "MasuCntMenu" => {:masu_cnt_menu, -2_147_483_648..2_147_483_647},
    "MasuCnt" => {:size, 6..20},
    "EndInterVal" => {:end_interval, -9_223_372_036_854_775_808..9_223_372_036_854_775_807}
  }
  @colors %{
    "PlayerColor1" => :player_color1,
    "PlayerColor2" => :player_color2,
    "BackGroundColor" => :background_color,
    "BorderColor" => :border_color
  }

  @doc "Parses page settings JSON and validates supported values."
  def parse("null"), do: {:ok, %Setting{}}

  def parse(json) do
    with {:ok, map} when is_map(map) <- JSON.decode(json),
         {:ok, setting} <- parse_map(map),
         :ok <- Setting.validate(setting) do
      {:ok, setting}
    else
      _ -> {:error, :invalid_setting}
    end
  end

  defp parse_map(map) do
    Enum.reduce_while(map, {:ok, %Setting{}}, fn {key, value}, {:ok, s} ->
      cond do
        Map.has_key?(@ints, key) ->
          {field, range} = Map.fetch!(@ints, key)

          if is_integer(value) and value in range,
            do: {:cont, {:ok, Map.put(s, field, value)}},
            else: {:halt, {:error, :invalid}}

        key == "Player" ->
          case value do
            1 -> {:cont, {:ok, %{s | player: :black}}}
            2 -> {:cont, {:ok, %{s | player: :white}}}
            _ -> {:halt, {:error, :invalid}}
          end

        key == "EndAnim" ->
          case value do
            0 -> {:cont, {:ok, %{s | end_anim: false}}}
            1 -> {:cont, {:ok, %{s | end_anim: true}}}
            _ -> {:halt, {:error, :invalid}}
          end

        Map.has_key?(@colors, key) ->
          field = Map.fetch!(@colors, key)

          if is_binary(value) and byte_size(value) <= 64,
            do: {:cont, {:ok, Map.put(s, field, value)}},
            else: {:halt, {:error, :invalid}}

        true ->
          {:cont, {:ok, s}}
      end
    end)
  end
end

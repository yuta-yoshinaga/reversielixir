defmodule ReversiElixir.Domain.Setting do
  @moduledoc "Parses and validates page settings for a Reversi game."
  defstruct mode: 0,
            level: 1,
            player: :black,
            assist: 1,
            speed: 1,
            end_anim: true,
            masu_cnt_menu: 1,
            size: 8,
            end_interval: 500,
            player_color1: "#000000",
            player_color2: "#FFFFFF",
            background_color: "#00FF00",
            border_color: "#000000"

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
  def from_json("null"), do: {:ok, %__MODULE__{}}

  def from_json(json) do
    with {:ok, map} when is_map(map) <- JSON.decode(json),
         {:ok, setting} <- parse(map),
         :ok <- validate(setting) do
      {:ok, setting}
    else
      _ -> {:error, :invalid_setting}
    end
  end

  defp parse(map) do
    Enum.reduce_while(map, {:ok, %__MODULE__{}}, fn {key, value}, {:ok, s} ->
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

  @doc "Checks board size and page color lengths."
  def validate(%__MODULE__{size: n} = s) when n in 6..20 do
    if Enum.all?(
         [s.player_color1, s.player_color2, s.background_color, s.border_color],
         &(byte_size(&1) <= 64)
       ), do: :ok, else: {:error, :invalid_setting}
  end

  def validate(_), do: {:error, :invalid_setting}
  @doc "Returns the CPU move delay in milliseconds."
  def play_cpu_interval(%__MODULE__{speed: 0}), do: 0
  def play_cpu_interval(%__MODULE__{speed: 1}), do: 500
  def play_cpu_interval(_), do: 1000
  @doc "Returns the changed square delay in milliseconds."
  def play_draw_interval(%__MODULE__{speed: 0}), do: 0
  def play_draw_interval(%__MODULE__{speed: 1}), do: 50
  def play_draw_interval(_), do: 100

  @doc "Returns the final animation step delay in milliseconds."
  def end_draw_interval(%__MODULE__{speed: speed, size: n}),
    do: div(Enum.at([1000, 3000, 6000], speed), n * n)
end

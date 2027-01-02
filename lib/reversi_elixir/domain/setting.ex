defmodule ReversiElixir.Domain.Setting do
  @moduledoc "Stores and validates settings for a Reversi game."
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

  @doc "Checks board size and color value lengths."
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

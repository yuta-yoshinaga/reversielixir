defmodule ReversiElixir.Domain.SettingTest do
  use ExUnit.Case, async: true
  alias ReversiElixir.Domain.Setting

  test "defaults, numeric parsing and strict types" do
    assert {:ok, s} = Setting.from_json(~s({"Mode":1,"MasuCnt":6,"ignored":true}))
    assert {s.mode, s.size, s.player} == {1, 6, :black}
    assert {:error, _} = Setting.from_json(~s({"MasuCnt":"8"}))
    assert {:error, _} = Setting.from_json(~s({"EndAnim":null}))
  end

  test "intervals and color validation match page settings" do
    s = %Setting{speed: 2, size: 6, end_interval: -8}

    assert {Setting.play_cpu_interval(s), Setting.play_draw_interval(s),
            Setting.end_draw_interval(s)} ==
             {1000, 100, 166}

    assert {:error, :invalid_setting} =
             Setting.validate(%{s | player_color1: String.duplicate("x", 65)})
  end
end

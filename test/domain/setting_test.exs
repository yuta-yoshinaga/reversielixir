defmodule ReversiElixir.Domain.SettingTest do
  use ExUnit.Case, async: true
  alias ReversiElixir.Domain.Setting

  test "defaults, numeric parsing and strict types" do
    assert {:ok, s} = Setting.from_json(~s({"Mode":1,"MasuCnt":6,"ignored":true}))
    assert {s.mode, s.size, s.player} == {1, 6, :black}
    assert {:error, _} = Setting.from_json(~s({"MasuCnt":"8"}))
    assert {:error, _} = Setting.from_json(~s({"EndAnim":null}))
  end
end

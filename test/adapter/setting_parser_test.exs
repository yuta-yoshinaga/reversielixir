defmodule ReversiElixir.Adapter.SettingParserTest do
  use ExUnit.Case, async: true
  alias ReversiElixir.Adapter.SettingParser

  test "defaults, numeric parsing and strict types" do
    assert {:ok, s} = SettingParser.parse(~s({"Mode":1,"MasuCnt":6,"ignored":true}))
    assert {s.mode, s.size, s.player} == {1, 6, :black}
    assert {:error, _} = SettingParser.parse(~s({"MasuCnt":"8"}))
    assert {:error, _} = SettingParser.parse(~s({"EndAnim":null}))
  end
end

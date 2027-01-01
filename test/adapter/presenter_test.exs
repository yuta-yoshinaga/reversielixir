defmodule ReversiElixir.Adapter.PresenterTest do
  use ExUnit.Case, async: true

  test "keeps protocol field order and empty response" do
    assert ReversiElixir.Adapter.Presenter.output_unknown() ==
             ~s({"Auth":"","Callbacks":{"Funcs":[]}})
  end
end

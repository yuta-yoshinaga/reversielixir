defmodule ReversiElixir.Adapter.PresenterTest do
  use ExUnit.Case, async: true

  test "keeps protocol field order and empty response" do
    assert ReversiElixir.Adapter.Presenter.output_unknown() ==
             ~s({"Auth":"","Callbacks":{"Funcs":[]}})
  end

  test "formats event parameters as strings in callback order" do
    event = {:draw, {1, 2}, :white, 2, 3}

    assert ReversiElixir.Adapter.Presenter.output([event]) ==
             ~s({"Auth":"[SUCCESS]","Callbacks":{"Funcs":[{"Function":"DrawSingle","Param1":"1","Param2":"2","Param3":"2","Param4":"2","Param5":"3"}]}})
  end
end

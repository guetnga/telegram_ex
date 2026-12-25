defmodule TelegramEx.Codegen.GeneratorTest do
  use ExUnit.Case, async: true
  alias TelegramEx.Codegen.{Generator, HTMLParser}

  @html """
  <div id="dev_page_content">
  <h4>Sample</h4><p>Example object.</p>
  <table><thead><tr><th>Field</th><th>Type</th><th>Description</th></tr></thead>
  <tbody><tr><td>id</td><td>Integer</td><td>Identifier</td></tr>
  <tr><td>children</td><td>Array of Sample</td><td><em>Optional</em>. Children</td></tr></tbody></table>
  <h4>fetchSample</h4><p>Returns an Array of <a>Sample</a> objects.</p>
  <table><thead><tr><th>Parameter</th><th>Type</th><th>Required</th><th>Description</th></tr></thead>
  <tbody><tr><td>key</td><td>Integer or String</td><td>Yes</td><td>Lookup key</td></tr></tbody></table>
  <h4>close</h4><p>Returns <em>True</em> on success.</p>
  </div>
  """

  test "type expressions preserve nesting and primitives" do
    assert HTMLParser.parse_type!("Array of Array of InputFile or String") ==
             {:array, {:array, {:union, [{:ref, "InputFile"}, :string]}}}

    assert Enum.map(~w(Integer Float String Boolean), &HTMLParser.parse_type!/1) ==
             [:integer, :float, :string, :boolean]
  end

  test "HTML gives an independent schema with required parameters and typed results" do
    schema = HTMLParser.parse!(@html)
    assert [fetch, close] = schema.methods
    assert close.result == {:literal, true}
    assert fetch.result == {:array, {:ref, "Sample"}}

    assert [%{required?: true, name: "key", type: {:union, [:integer, :string]}}] =
             fetch.parameters

    assert [%{required?: true}, %{required?: false}] = hd(schema.types).fields

    assert_raise ArgumentError, ~r/unknown Telegram type/, fn ->
      HTMLParser.parse!(String.replace(@html, "Array of Sample", "Missing"))
    end
  end

  test "formatted modules and method specs are deterministic" do
    schema = HTMLParser.parse!(@html)
    files = Generator.generate(schema)
    assert files == Generator.generate(%{schema | methods: Enum.reverse(schema.methods)})
    type = files["types/sample.ex"]
    assert type =~ "Example object."
    assert type =~ "defstruct [:id, :children]"
    assert type =~ "children: list(TelegramEx.Types.Sample.t()) | nil"
    api = files["bot_api.ex"]
    assert api =~ "Lookup key"
    assert api =~ "key: integer() | String.t()"
    assert api =~ "{:ok, list(TelegramEx.Types.Sample.t())}"

    for {_, source} <- files do
      assert source == IO.iodata_to_binary(Code.format_string!(source)) <> "\n"
    end
  end
end

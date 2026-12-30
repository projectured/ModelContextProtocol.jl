using ModelContextProtocol: read_json, write_json, from_json, JSONObject

@testset "read_json" begin
    @testset "containers" begin
        value = read_json("""{"a":{"b":[{"c":null}]},"d":[],"e":{}}""")
        @test value isa JSONObject
        @test value["a"] isa JSONObject                 # every depth has the same type
        @test value["a"]["b"][1] isa JSONObject
        @test haskey(value["a"]["b"][1], "c") && value["a"]["b"][1]["c"] === nothing
        @test isempty(value["d"]) && value["e"] isa JSONObject
        @test !haskey(value, :a)                        # keys are strings
    end

    @testset "numbers" begin
        # One JSON number, however it is spelled
        for text in ("42", "42.0", "4.2e1", "420e-1")
            @test read_json(text) === 42
        end
        @test read_json("1e3") === 1000
        @test read_json("-0.0") === 0
        @test read_json("1.5") === 1.5
        @test read_json("""{"a":[1.0,{"b":2.0}]}""") == Dict("a" => Any[1, Dict("b" => 2)])
        @test read_json("""{"a":[1.0]}""")["a"][1] isa Int64
        @test read_json("[1.5,2]")[2] isa Int64         # a neighbour does not change the type
        # The limits of Int64: one more is a Float64
        @test read_json("9223372036854775807") === typemax(Int64)
        @test read_json("-9223372036854775808") === typemin(Int64)
        @test read_json("9223372036854775808") === 0x1p63
        @test read_json("-9223372036854775809") === -0x1p63
        @test read_json("9007199254740993") === 9007199254740993
        # No Float64 can hold these
        @test_throws ArgumentError read_json("1e999")
        @test_throws ArgumentError read_json("[1" * "0"^400 * "]")
    end

    @testset "invalid text" begin
        for text in ("", "{", "[1,]", "{\"a\":1,}", "nul", "NaN", "{} x", "this is no JSON")
            @test_throws Exception read_json(text)
        end
    end
end

@testset "write_json" begin
    @test write_json(Dict{String,Any}("a" => nothing)) == """{"a":null}"""
    @test write_json([1, 1.0, true, missing, :a, "é\"\n"]) == """[1,1.0,true,null,"a","é\\"\\n"]"""
    # The order of the dictionary is the order of the text
    @test write_json(LittleDict("z" => 1, "a" => 2)) == """{"z":1,"a":2}"""
    @test_throws Exception write_json(NaN)
    @test_throws Exception write_json([Inf])
    @test_throws ArgumentError write_json(sin)
    @test_throws ArgumentError write_json(Dict("a" => [sin]))
end

@testset "wire form of the results" begin
    @test write_json(ListPromptsResult(prompts = Dict{String,Any}[])) == """{"prompts":[]}"""
    @test write_json(ListPromptsResult(prompts = Dict{String,Any}[], nextCursor = "x")) ==
          """{"prompts":[],"nextCursor":"x"}"""
    @test write_json(CallToolResult(content = Dict{String,Any}[], is_error = true)) ==
          """{"content":[],"isError":true}"""
    @test write_json(ClientCapabilities()) == "{}"
    @test write_json(ClientCapabilities(roots = Dict("listChanged" => true), sampling = Dict{String,Any}())) ==
          """{"roots":{"listChanged":true}}"""
    @test write_json(PromptMessage(content = TextContent(text = "t"), role = assistant)) ==
          """{"content":{"type":"text","text":"t","annotations":null,"_meta":null},"role":"assistant"}"""
end

@testset "from_json" begin
    object(text) = read_json(text)
    params = from_json(CallToolParams, object("""{"name":"t","arguments":{"a":{"b":1}},"extra":5}"""))
    @test params.name == "t"
    @test params.arguments["a"]["b"] === 1
    @test params.task === nothing
    # An optional key can be absent or null
    @test from_json(ListToolsParams, object("""{"cursor":null}""")).cursor === nothing
    @test from_json(ListToolsParams, object("""{"x":1}""")).cursor === nothing
    # A wrong type is an error, not an absent value
    @test_throws ArgumentError from_json(ListToolsParams, object("""{"cursor":5}"""))
    @test_throws ArgumentError from_json(CallToolParams, object("""{"arguments":{}}"""))
    @test_throws ArgumentError from_json(CallToolParams, object("""{"name":"t","arguments":[1]}"""))
    @test_throws ArgumentError from_json(GetPromptParams, object("""{"name":"p","arguments":{"a":5}}"""))
    @test_throws ArgumentError from_json(CallToolParams, 5)

    initialize = from_json(InitializeParams, object("""{"protocolVersion":"2025-06-18",
        "capabilities":{"roots":{"listChanged":true},"experimental":{"a":{"b":1}},"elicitation":{}},
        "clientInfo":{"name":"c","version":"1"}}"""))
    @test initialize.capabilities.roots == Dict("listChanged" => true)
    @test initialize.capabilities.experimental["a"]["b"] === 1
    @test initialize.capabilities.sampling === nothing
    @test initialize.clientInfo.name == "c" && initialize.clientInfo.title === nothing
    @test_throws ArgumentError from_json(InitializeParams, object("""{"capabilities":{}}"""))
end

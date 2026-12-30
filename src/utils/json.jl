# src/utils/json.jl
# How the package reads and writes JSON: the one place that knows the JSON package.

"""
    JSONObject

The type of every parsed JSON object, at every depth: a `Dict` with texts as keys.
"""
const JSONObject = Dict{String,Any}

"""
    read_json(text) -> Any

Parse a JSON text. Objects are [`JSONObject`](@ref)s, arrays are `Vector{Any}`, `null`
is `nothing`.

A number that denotes a whole value in the range of `Int64` is an `Int64`, however it
is spelled: `42`, `42.0`, and `4.2e1` are the same JSON number, and clients differ in
the spelling that they send. Every other number is a `Float64`. A number that no
`Float64` can hold is an error.

# Arguments
- `text`: The JSON text, a `String` or a vector of bytes

# Returns
- `Any`: The parsed value
"""
read_json(text) = copy_plain(JSON.parse(text))

"""
    read_json_object(text) -> JSONObject

Parse a JSON text that must hold an object at its root (see [`read_json`](@ref)).
"""
read_json_object(text)::JSONObject = read_json(text)

# The own object type of the JSON package is a linked list: fast to fill, slow to search.
# One walk copies it into the `Dict`s that the package promises, and settles the numbers.
function copy_plain(object::JSON.Object{String,Any})
    plain = JSONObject()
    for (key, value) in object
        plain[key] = copy_plain(value)
    end
    return plain
end

function copy_plain(array::Vector{Any})
    for (index, value) in pairs(array)
        value isa Union{String,Int64,Bool,Nothing} || (array[index] = copy_plain(value))
    end
    return array
end

copy_plain(value::Union{Float64,BigInt,BigFloat}) = normalize_number(value)
copy_plain(value) = value

# The upper bound is 2^63, the first Float64 above the range of Int64
normalize_number(value::Float64) =
    isinteger(value) && -0x1p63 <= value < 0x1p63 ? Int64(value) : value

function normalize_number(value::Union{BigInt,BigFloat})
    float = Float64(value)
    isfinite(float) || throw(ArgumentError("a JSON number is out of the range of Float64"))
    float
end

# How the package writes: a function is an error, where JSON.jl writes its name. A handler
# that puts one into its result or its state made a mistake, and must hear of it.
struct WireStyle <: JSON.JSONStyle end

JSON.lower(::WireStyle, value::Function) =
    throw(ArgumentError("a function has no JSON form: $(value)"))

"""
    write_json(value) -> String

Serialize a value as JSON. The keys of a dictionary keep the order in which the
dictionary iterates. `NaN`, the infinities, and functions are errors, because JSON has
no form for them.

# Arguments
- `value`: The value to serialize

# Returns
- `String`: The JSON text
"""
write_json(value)::String = JSON.json(value; sort_keys = false, style = WireStyle())

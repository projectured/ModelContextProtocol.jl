# src/utils/serialization.jl

# How the protocol types become JSON (`JSON.lower`) and how the typed params are read
# back from a parsed JSON object (`from_json`). Both sides are written out per type:
# the wire keys are part of the protocol, not of the Julia structs.

# --- Write -------------------------------------------------------------------------

"""
    JSON.lower(result::ResponseResult) -> LittleDict{String,Any}

The wire form of a result or of a structure inside a result, with its keys in the order
of the fields. A field that the spec leaves out when it has no value is absent.
"""
function JSON.lower(result::CallToolResult)
    # The spec keys: clients rely on `isError` to detect tool errors
    wire = LittleDict{String,Any}(
        "content" => result.content,
        "isError" => result.is_error
    )
    !isnothing(result.structured_content) && (wire["structuredContent"] = result.structured_content)
    !isnothing(result._meta) && (wire["_meta"] = result._meta)
    return wire
end

function JSON.lower(result::ListPromptsResult)
    wire = LittleDict{String,Any}("prompts" => result.prompts)
    !isnothing(result.nextCursor) && (wire["nextCursor"] = result.nextCursor)
    return wire
end

function JSON.lower(capabilities::ClientCapabilities)
    wire = LittleDict{String,Any}()
    for (key, value) in ("experimental" => capabilities.experimental,
                         "roots" => capabilities.roots,
                         "sampling" => capabilities.sampling)
        isnothing(value) || isempty(value) || (wire[key] = value)
    end
    return wire
end

JSON.lower(result::InitializeResult) = LittleDict{String,Any}(
    "serverInfo" => result.serverInfo,
    "capabilities" => result.capabilities,
    "protocolVersion" => result.protocolVersion,
    "instructions" => result.instructions
)

JSON.lower(result::ListResourcesResult) = LittleDict{String,Any}(
    "resources" => result.resources,
    "nextCursor" => result.nextCursor
)

JSON.lower(result::ReadResourceResult) = LittleDict{String,Any}(
    "contents" => result.contents
)

JSON.lower(result::ListToolsResult) = LittleDict{String,Any}(
    "tools" => result.tools,
    "nextCursor" => result.nextCursor
)

JSON.lower(result::GetPromptResult) = LittleDict{String,Any}(
    "description" => result.description,
    "messages" => result.messages
)

JSON.lower(message::PromptMessage) = LittleDict{String,Any}(
    "content" => message.content,
    "role" => string(message.role)
)

JSON.lower(error::ErrorInfo) = LittleDict{String,Any}(
    "code" => error.code,
    "message" => error.message,
    "data" => error.data
)

# --- Read --------------------------------------------------------------------------

"""
    from_json(::Type{T}, value) -> T

Build the protocol type `T` from a parsed JSON object (see [`read_json`](@ref)). Keys
that `T` does not know are ignored. A required key that is absent, or a value of the
wrong JSON type, is an `ArgumentError`; an optional key can be absent or `null`.
"""
function from_json end

from_json(::Type{T}, value) where {T} =
    throw(ArgumentError(value === nothing ? "$(nameof(T)) is missing" : "$(nameof(T)) must be an object"))

function get_text(object::JSONObject, key::String)::String
    value = get(object, key, nothing)
    value isa String || throw(ArgumentError("'$(key)' must be a string"))
    return value
end

function get_optional_text(object::JSONObject, key::String)::Union{String,Nothing}
    value = get(object, key, nothing)
    value isa Union{String,Nothing} || throw(ArgumentError("'$(key)' must be a string or null"))
    return value
end

function get_optional_object(object::JSONObject, key::String)::Union{JSONObject,Nothing}
    value = get(object, key, nothing)
    value isa Union{JSONObject,Nothing} || throw(ArgumentError("'$(key)' must be an object or null"))
    return value
end

# An object whose values all have the type `V`; `name` is the JSON name of `V`
function get_optional_map(::Type{V}, name::String, object::JSONObject, key::String)::Union{Dict{String,V},Nothing} where {V}
    entries = get_optional_object(object, key)
    entries === nothing && return nothing
    map = Dict{String,V}()
    for (entry_key, value) in entries
        value isa V || throw(ArgumentError("'$(key).$(entry_key)' must be $(name)"))
        map[entry_key] = value
    end
    return map
end

function get_float(object::JSONObject, key::String)::Float64
    value = get(object, key, nothing)
    value isa Union{Int64,Float64} || throw(ArgumentError("'$(key)' must be a number"))
    return Float64(value)
end

from_json(::Type{ClientCapabilities}, object::JSONObject) = ClientCapabilities(
    experimental = get_optional_map(JSONObject, "an object", object, "experimental"),
    roots = get_optional_map(Bool, "a boolean", object, "roots"),
    sampling = get_optional_object(object, "sampling")
)

from_json(::Type{Implementation}, object::JSONObject) = Implementation(
    name = get_text(object, "name"),
    version = get_text(object, "version"),
    title = get_optional_text(object, "title"),
    description = get_optional_text(object, "description")
)

from_json(::Type{InitializeParams}, object::JSONObject) = InitializeParams(
    capabilities = from_json(ClientCapabilities, get(object, "capabilities", nothing)),
    clientInfo = from_json(Implementation, get(object, "clientInfo", nothing)),
    protocolVersion = get_optional_text(object, "protocolVersion")
)

from_json(::Type{ListResourcesParams}, object::JSONObject) =
    ListResourcesParams(cursor = get_optional_text(object, "cursor"))

from_json(::Type{ListResourceTemplatesParams}, object::JSONObject) =
    ListResourceTemplatesParams(cursor = get_optional_text(object, "cursor"))

from_json(::Type{ListToolsParams}, object::JSONObject) =
    ListToolsParams(cursor = get_optional_text(object, "cursor"))

from_json(::Type{ListPromptsParams}, object::JSONObject) =
    ListPromptsParams(cursor = get_optional_text(object, "cursor"))

from_json(::Type{ListTasksParams}, object::JSONObject) =
    ListTasksParams(cursor = get_optional_text(object, "cursor"))

from_json(::Type{ReadResourceParams}, object::JSONObject) =
    ReadResourceParams(uri = get_text(object, "uri"))

from_json(::Type{SubscribeParams}, object::JSONObject) =
    SubscribeParams(uri = get_text(object, "uri"))

from_json(::Type{UnsubscribeParams}, object::JSONObject) =
    UnsubscribeParams(uri = get_text(object, "uri"))

from_json(::Type{SubscriptionsListenParams}, object::JSONObject) =
    SubscriptionsListenParams(notifications = get_optional_object(object, "notifications"))

from_json(::Type{CallToolParams}, object::JSONObject) = CallToolParams(
    name = get_text(object, "name"),
    arguments = get_optional_object(object, "arguments"),
    task = get_optional_object(object, "task")
)

from_json(::Type{GetPromptParams}, object::JSONObject) = GetPromptParams(
    name = get_text(object, "name"),
    arguments = get_optional_map(String, "a string", object, "arguments")
)

from_json(::Type{CompletionReference}, object::JSONObject) = CompletionReference(
    type = get_text(object, "type"),
    name = get_optional_text(object, "name"),
    uri = get_optional_text(object, "uri")
)

from_json(::Type{CompletionArgument}, object::JSONObject) = CompletionArgument(
    name = get_text(object, "name"),
    value = get_text(object, "value")
)

from_json(::Type{CompleteParams}, object::JSONObject) = CompleteParams(
    ref = from_json(CompletionReference, get(object, "ref", nothing)),
    argument = from_json(CompletionArgument, get(object, "argument", nothing)),
    context = get_optional_object(object, "context")
)

from_json(::Type{SetLevelParams}, object::JSONObject) =
    SetLevelParams(level = get_text(object, "level"))

from_json(::Type{GetTaskParams}, object::JSONObject) =
    GetTaskParams(taskId = get_text(object, "taskId"))

from_json(::Type{TaskResultParams}, object::JSONObject) =
    TaskResultParams(taskId = get_text(object, "taskId"))

from_json(::Type{CancelTaskParams}, object::JSONObject) =
    CancelTaskParams(taskId = get_text(object, "taskId"))

function from_json(::Type{UpdateTaskParams}, object::JSONObject)
    responses = get_optional_object(object, "inputResponses")
    responses === nothing && throw(ArgumentError("'inputResponses' must be an object"))
    return UpdateTaskParams(taskId = get_text(object, "taskId"), inputResponses = responses)
end

function from_json(::Type{ProgressParams}, object::JSONObject)
    token = get(object, "progress_token", nothing)
    token isa ProgressToken || throw(ArgumentError("'progress_token' must be a string or an integer"))
    return ProgressParams(
        progress_token = token,
        progress = get_float(object, "progress"),
        total = isnothing(get(object, "total", nothing)) ? nothing : get_float(object, "total")
    )
end

function from_json(::Type{ErrorInfo}, object::JSONObject)
    code = get(object, "code", nothing)
    code isa Int || throw(ArgumentError("'code' must be an integer"))
    return ErrorInfo(
        code = code,
        message = get_text(object, "message"),
        data = get_optional_object(object, "data")
    )
end

"""
    content2dict(content::Content) -> Dict{String,Any}

Convert a Content object to its dictionary representation for JSON serialization.

# Arguments
- `content::Content`: The content object to convert

# Returns
- `Dict{String,Any}`: Dictionary representation of the content

# Examples
```julia
text_content = TextContent(text="Hello", type="text")
dict = content2dict(text_content)
# Returns: Dict("type" => "text", "text" => "Hello", "annotations" => Dict())
```
"""
function content2dict end

# TextContent conversion
function content2dict(content::TextContent)
    result = LittleDict{String,Any}(
        "type" => "text",
        "text" => content.text
    )
    # Add optional fields if present
    !isnothing(content.annotations) && (result["annotations"] = content.annotations)
    !isnothing(content._meta) && (result["_meta"] = content._meta)
    return result
end

# ImageContent conversion
function content2dict(content::ImageContent)
    result = LittleDict{String,Any}(
        "type" => "image",
        "data" => base64encode(content.data),
        "mimeType" => content.mime_type
    )
    # Add optional fields if present
    !isnothing(content.annotations) && (result["annotations"] = content.annotations)
    !isnothing(content._meta) && (result["_meta"] = content._meta)
    return result
end

# AudioContent conversion
function content2dict(content::AudioContent)
    result = LittleDict{String,Any}(
        "type" => "audio",
        "data" => base64encode(content.data),
        "mimeType" => content.mime_type
    )
    # Add optional fields if present
    !isnothing(content.annotations) && (result["annotations"] = content.annotations)
    !isnothing(content._meta) && (result["_meta"] = content._meta)
    return result
end

# EmbeddedResource conversion
function content2dict(content::EmbeddedResource)
    result = LittleDict{String,Any}(
        "type" => "resource",
        "resource" => content.resource
    )
    # Add optional fields if present
    !isnothing(content.annotations) && (result["annotations"] = content.annotations)
    !isnothing(content._meta) && (result["_meta"] = content._meta)
    return result
end

# ResourceLink conversion (new in MCP protocol 2025-06-18)
function content2dict(content::ResourceLink)
    result = LittleDict{String,Any}(
        "type" => "resource_link",
        "uri" => content.uri,
        "name" => content.name
    )

    # Add optional fields if present
    !isnothing(content.description) && (result["description"] = content.description)
    !isnothing(content.mime_type) && (result["mimeType"] = content.mime_type)
    !isnothing(content.size) && (result["size"] = content.size)
    !isnothing(content.title) && (result["title"] = content.title)
    !isnothing(content.annotations) && (result["annotations"] = content.annotations)
    !isnothing(content._meta) && (result["_meta"] = content._meta)

    return result
end

# Generic fallback for unknown content types
function content2dict(content::Content)
    throw(ArgumentError("Unsupported content type: $(typeof(content))"))
end

# Let `Content` objects be placed directly into fields/collections typed
# `Dict{String,Any}` — notably `CallToolResult.content::Vector{Dict{String,Any}}`. Tool
# handlers (and the docs) construct
# `CallToolResult(content = [TextContent(...)], is_error = true)`; without this method the
# per-element field conversion throws `MethodError(convert, Dict{String,Any}, TextContent)`.
# Routing through `content2dict` makes the wire shape identical to the auto-wrap path.
Base.convert(::Type{Dict{String,Any}}, content::Content) = Dict{String,Any}(content2dict(content))


using HTTP
using JSON3

include(joinpath(@__DIR__, "src", "MatrixCalculator.jl"))
using .MatrixCalculator

#конфигурация
const PORT                  = parse(Int, get(ENV, "JULIA_PORT", "5001"))
const MAX_SESSIONS          = parse(Int, get(ENV, "MAX_SESSIONS", "1000"))
const MAX_HISTORY_ITEMS     = parse(Int, get(ENV, "MAX_HISTORY_ITEMS", "20"))
const MAX_EXPRESSION_LENGTH = parse(Int, get(ENV, "MAX_EXPRESSION_LENGTH", "5000"))

#хранилище сессий (LRU по sid)
mutable struct Session
    evaluator::ExpressionEvaluator
    lock::ReentrantLock
end

const SESSIONS      = Dict{String, Session}()
const SESSION_ORDER = String[]
const SESSION_LOCK  = ReentrantLock()

function get_session(sid::String)::Session
    lock(SESSION_LOCK)
    try
        if haskey(SESSIONS, sid)
            idx = findfirst(==(sid), SESSION_ORDER)
            idx !== nothing && deleteat!(SESSION_ORDER, idx)
            push!(SESSION_ORDER, sid)
            return SESSIONS[sid]
        end
        if length(SESSION_ORDER) >= MAX_SESSIONS
            evict = popfirst!(SESSION_ORDER)
            delete!(SESSIONS, evict)
        end
        s = Session(ExpressionEvaluator(), ReentrantLock())
        SESSIONS[sid] = s
        push!(SESSION_ORDER, sid)
        return s
    finally
        unlock(SESSION_LOCK)
    end
end

function delete_session(sid::String)
    lock(SESSION_LOCK)
    try
        delete!(SESSIONS, sid)
        idx = findfirst(==(sid), SESSION_ORDER)
        idx !== nothing && deleteat!(SESSION_ORDER, idx)
    finally
        unlock(SESSION_LOCK)
    end
end

#хелперы
json_response(status::Int, data) = HTTP.Response(
    status,
    ["Content-Type" => "application/json; charset=utf-8"],
    JSON3.write(data),
)

function _extract_bytes(x)::Union{Vector{UInt8}, Nothing}
    if x === nothing
        return nothing
    elseif x isa AbstractVector{UInt8}
        return collect(x)
    elseif x isa String
        return Vector{UInt8}(codeunits(x))
    elseif x isa AbstractString
        return Vector{UInt8}(codeunits(String(x)))
    elseif x isa IO
        return read(x)
    end

    if isstructtype(typeof(x)) && fieldcount(typeof(x)) >= 1
        f1 = getfield(x, 1)
        if f1 isa AbstractVector{UInt8}
            start = 1
            if fieldcount(typeof(x)) >= 2
                f2 = getfield(x, 2)
                if f2 isa Integer && 1 <= f2 <= length(f1) + 1
                    start = Int(f2)
                end
            end
            return collect(f1[start:end])
        end
    end

    if hasfield(typeof(x), :bytes) && getfield(x, :bytes) isa AbstractVector{UInt8}
        bytes = getfield(x, :bytes)
        offset = hasfield(typeof(x), :offset) ? Int(getfield(x, :offset)) : 1
        return collect(bytes[offset:end])
    end

    try
        return collect(UInt8, x)
    catch
        return nothing
    end
end

function _read_body(req::HTTP.Request)::String
    candidates = Any[req.body]

    try
        push!(candidates, HTTP.payload(req))
    catch
    end

    for cand in candidates
        cand === nothing && continue
        if cand isa String
            return cand
        elseif cand isa AbstractString
            return String(cand)
        end
        bytes = _extract_bytes(cand)
        if bytes !== nothing
            return String(bytes)
        end
    end

    @warn "Cannot extract request body" body_type=typeof(req.body)
    return ""
end

function _parse_body(raw::String)::Union{Dict{String, Any}, Nothing}
    if isempty(strip(raw))
        @warn "Empty request body"
        return nothing
    end

    try
        obj = JSON3.read(raw)
        if obj isa JSON3.Object
            d = Dict{String, Any}()
            for (k, v) in pairs(obj)
                d[String(k)] = v
            end
            return d
        else
            @error "JSON root is not an object" raw=raw
            return nothing
        end
    catch e
        @error "Failed to parse JSON body" exception=(e, catch_backtrace()) raw=raw
        return nothing
    end
end

function _str_or_empty(body, key::String)
    v = get(body, key, "")
    v === nothing && return ""
    return String(v)
end

function _bool_or(body, key::String, default::Bool)
    v = get(body, key, default)
    v === nothing && return default
    return Bool(v)
end

#Handlers
function handle_compute(raw_body::String)
    payload = _parse_body(raw_body)
    payload === nothing && return json_response(400, Dict(
        "ok" => false, "error" => "Некорректный JSON", "error_type" => "ParserError"
    ))

    sid = _str_or_empty(payload, "sid")
    expr = String(strip(_str_or_empty(payload, "expression")))
    stateful = _bool_or(payload, "stateful", true)

    isempty(expr) && return json_response(400, Dict(
        "ok" => false, "error" => "Пустое выражение", "error_type" => "ParserError"
    ))
    length(expr) > MAX_EXPRESSION_LENGTH && return json_response(400, Dict(
        "ok" => false, "error" => "Выражение слишком длинное", "error_type" => "ParserError"
    ))

    ephemeral = !stateful || isempty(sid)
    session   = ephemeral ? Session(ExpressionEvaluator(), ReentrantLock()) : get_session(sid)

    result     = nothing
    err_status = 0
    err_body   = nothing

    lock(session.lock)
    try
        result = evaluate(session.evaluator, expr)
    catch e
        if e isa ParserError
            err_status = 400
            err_body   = Dict("ok" => false, "error" => e.msg, "error_type" => "ParserError")
        elseif e isa OperationError
            err_status = 400
            err_body   = Dict("ok" => false, "error" => e.msg, "error_type" => "OperationError")
        elseif e isa MatrixError
            err_status = 400
            err_body   = Dict("ok" => false, "error" => string(e), "error_type" => "MatrixError")
        else
            @error "Unexpected error in /compute" exception=(e, catch_backtrace())
            err_status = 500
            err_body   = Dict(
                "ok" => false,
                "error" => "Внутренняя ошибка сервера",
                "error_type" => "ServerError"
            )
        end
    finally
        unlock(session.lock)
    end

    err_status != 0 && return json_response(err_status, err_body)

    ev = session.evaluator
    h  = ev.history
    start_idx = max(1, length(h) - MAX_HISTORY_ITEMS + 1)
    history_payload = [
        Dict("expr" => String(expr_str), "pretty" => format_result(res)["pretty"])
        for (expr_str, res) in h[start_idx:end]
    ]

    resp = Dict{String, Any}(
        "ok"      => true,
        "result"  => format_result(result),
        "history" => history_payload,
    )

    if stateful && !isempty(sid)
        vars_payload = Dict{String, String}()
        for (name, val) in ev.env
            vars_payload[name] = format_result(val)["pretty"]
        end
        resp["variables"] = vars_payload
    end

    return json_response(200, resp)
end

function handle_reset(raw_body::String)
    payload = _parse_body(raw_body)
    if payload !== nothing
        sid = _str_or_empty(payload, "sid")
        isempty(sid) || delete_session(sid)
    end
    return json_response(200, Dict("ok" => true, "message" => "Состояние сброшено"))
end

function handle_request(req::HTTP.Request)
    path = string(req.target)
    q = findfirst('?', path)
    q !== nothing && (path = path[1:prevind(path, q)])

    if req.method == "GET" && path == "/health"
        return json_response(200, Dict("ok" => true, "service" => "matrix-compute-julia"))
    elseif req.method == "POST" && path == "/compute"
        raw_body = _read_body(req)
        @info "POST /compute" body=raw_body
        return handle_compute(raw_body)
    elseif req.method == "POST" && path == "/reset"
        raw_body = _read_body(req)
        @info "POST /reset" body=raw_body
        return handle_reset(raw_body)
    else
        return json_response(404, Dict(
            "ok" => false, "error" => "Not found", "error_type" => "NotFound"
        ))
    end
end

#запуск
function main()
    @info "Starting Julia compute server" port=PORT max_sessions=MAX_SESSIONS
    HTTP.serve(handle_request, "0.0.0.0", PORT)
end

if abspath(PROGRAM_FILE) == @__FILE__
    main()
end